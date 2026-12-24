import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/delivery_prefs.dart';
import '../../core/api/session.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/location/location_service.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../../data/repositories/profile_repo.dart';
import '../../data/repositories/requests_repo.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import '../orders/order_widgets.dart';

/// Не больше 5 фото к заявке (зеркало backend `MAX_REQUEST_PHOTOS`).
const int kMaxRequestPhotos = 5;

/// Источник фото для заявки.
enum RequestPhotoSource { camera, gallery }

/// Выбор фото (подменяется в тестах).
typedef RequestPhotoPicker = Future<List<String>> Function(RequestPhotoSource source, int limit);

Future<List<String>> _defaultRequestPhotoPicker(RequestPhotoSource source, int limit) async {
  final picker = ImagePicker();
  if (source == RequestPhotoSource.camera) {
    final x = await picker.pickImage(source: ImageSource.camera, imageQuality: 85, maxWidth: 2048);
    return x == null ? const [] : [x.path];
  }
  if (limit <= 1) {
    final x = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 2048);
    return x == null ? const [] : [x.path];
  }
  final xs = await picker.pickMultiImage(imageQuality: 85, maxWidth: 2048, limit: limit);
  return xs.map((x) => x.path).toList();
}

const List<String> _timeKeys = ['asap', 'today', 'tomorrowMorning', 'tomorrowAfternoon', 'evening'];

/// Иконки услуг по slug категории; новая услуга без совпадения получает «гаечный ключ».
const Map<String, String> _categoryIconKeys = {
  'santehnik': 'droplets',
  'elektrik': 'zap',
  'remont-tehniki': 'laptop',
  'sborka-mebeli': 'sofa',
  'melkiy-remont': 'hammer',
};

/// Валидация формы заявки на услугу. Ключи: `category`, `description`, `address`, `name`, `phone`.
Map<String, String> validateServiceRequest({
  required bool requireCategory,
  required String categoryId,
  required String description,
  required String address,
  required String name,
  required String phone,
  required String errCategory,
  required String errDescription,
  required String errAddress,
  String? errVagueAddress,
  required String errName,
  required String errPhone,
  bool hasPoint = false,
  String landmark = '',
}) {
  final e = <String, String>{};
  if (requireCategory && categoryId.isEmpty) e['category'] = errCategory;
  if (description.trim().length < 3) e['description'] = errDescription;
  if (!hasPoint && isVagueAddress(landmark)) {
    final addr = address.trim();
    if (addr.length < 3) {
      e['address'] = errAddress;
    } else if (errVagueAddress != null && isVagueAddress(addr)) {
      e['address'] = errVagueAddress;
    }
  }
  if (name.trim().length < 2) e['name'] = errName;
  if (!phoneValid(phone)) e['phone'] = errPhone;
  return e;
}

/// Форма заявки на услугу мастера (раздел с `form == 'SERVICE'`):
/// услуга, описание, до 5 фото, адрес + ориентир, удобное время, контакты. Без SMS.
class RequestForm extends ConsumerStatefulWidget {
  const RequestForm({super.key, required this.section, this.photoPicker, this.onCreated});

  final SectionDetail section;
  final RequestPhotoPicker? photoPicker;
  final ValueChanged<ServiceRequest>? onCreated;

  @override
  ConsumerState<RequestForm> createState() => _RequestFormState();
}

class _RequestFormState extends ConsumerState<RequestForm> {
  final _description = TextEditingController();
  final _address = TextEditingController();
  final _landmark = TextEditingController();
  final _timeOwn = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController(text: '+992 ');
  String? _autoName;
  String? _autoPhone;
  String? _autoAddress;

  String _categoryId = '';
  String? _timeKey;
  GeoPoint? _point;
  bool _locating = false;
  final List<String> _photos = [];
  Map<String, String> _errors = const {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _prefill(ref.read(sessionProvider));
    // Имя и телефон могли поменять на другом устройстве — тихо освежаем профиль.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ref.read(sessionProvider) == null) return;
      unawaited(ref.read(profileRepoProvider).me().then((_) {}, onError: (_) {}));
    });
  }

  @override
  void dispose() {
    _description.dispose();
    _address.dispose();
    _landmark.dispose();
    _timeOwn.dispose();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _prefill(CustomerProfile? p) {
    final prefs = ref.read(deliveryPrefsProvider);
    // Профиль важнее прошлой заявки и приходит позже неё: своё подставленное значение обновляем, введённое клиентом — нет.
    if (_name.text.trim().isEmpty || _name.text == _autoName) {
      final n = (p?.name ?? '').trim().isNotEmpty ? p!.name!.trim() : prefs.name;
      if (n != null && n.isNotEmpty) _name.text = _autoName = n;
    }
    if (_phone.text.trim().length <= 5 || _phone.text == _autoPhone) {
      final ph = p?.effectivePhone ?? prefs.phone;
      if (ph != null && ph.isNotEmpty) _phone.text = _autoPhone = phoneMask(ph);
    }
    final def = preferredAddress(usableAddresses(p?.addresses));
    if (_address.text.trim().isEmpty) {
      final a = def?.text ?? draftForUnsaved(p?.addresses, prefsAddress: prefs.address, prefsLandmark: prefs.landmark).text;
      if (a.isNotEmpty) _address.text = _autoAddress = a;
    }
    if (_landmark.text.trim().isEmpty) {
      final lm = def?.landmark ?? prefs.landmark;
      if (lm != null && lm.trim().isNotEmpty) _landmark.text = lm.trim();
    }
    if (_point == null && (def?.hasPoint ?? false)) {
      _point = GeoPoint(lat: def!.lat!, lng: def.lng!);
    }
  }

  Future<void> _detectLocation() async {
    if (_locating || _busy) return;
    setState(() => _locating = true);
    try {
      final res = await ref.read(locationServiceProvider).getCurrentPosition();
      if (!mounted) return;
      if (res.isOk) {
        setState(() {
          _point = res.point;
          if (_address.text.trim().isEmpty) _address.text = context.t('address.myLocation');
        });
        _clearError('address');
        showToast(context, context.t('address.geoDone'), tone: ToastTone.success);
      } else {
        final key = switch (res.error) {
          GeoError.denied => 'address.geoDenied',
          GeoError.unsupported => 'address.geoUnsupported',
          _ => 'address.geoFailed',
        };
        showToast(context, context.t(key), tone: ToastTone.error);
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _clearError(String key) {
    if (_errors.containsKey(key)) setState(() => _errors = Map.of(_errors)..remove(key));
  }

  int get _photosLeft => kMaxRequestPhotos - _photos.length;

  Future<void> _pickPhotos() async {
    if (_photosLeft <= 0) {
      showToast(context, context.t('request.photosMax', {'max': kMaxRequestPhotos}));
      return;
    }
    final source = await showAppBottomSheet<RequestPhotoSource>(
      context,
      title: context.t('request.addPhoto'),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton(
            label: ctx.t('app.account.chat.camera'),
            icon: LucideIcons.camera,
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.lg,
            onPressed: () => Navigator.of(ctx).pop(RequestPhotoSource.camera),
          ),
          const SizedBox(height: 10),
          AppButton(
            label: ctx.t('app.account.chat.gallery'),
            icon: LucideIcons.images,
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.lg,
            onPressed: () => Navigator.of(ctx).pop(RequestPhotoSource.gallery),
          ),
        ],
      ),
    );
    if (source == null || !mounted) return;
    try {
      final picked = await (widget.photoPicker ?? _defaultRequestPhotoPicker)(source, _photosLeft);
      if (!mounted || picked.isEmpty) return;
      final overflow = picked.length > _photosLeft;
      setState(() => _photos.addAll(picked.take(_photosLeft)));
      if (overflow) showToast(context, context.t('request.photosMax', {'max': kMaxRequestPhotos}));
    } on PlatformException catch (_) {
      if (mounted) showToast(context, context.t('app.flow.note.pickError'), tone: ToastTone.error);
    }
  }

  /// Форма длинная: первое поле с ошибкой прокручиваем на экран целиком, вместе с текстом под ним.
  void _revealError(Map<String, String> errors) {
    final first = const ['category', 'description', 'address', 'name', 'phone'].where(errors.containsKey).firstOrNull;
    final key = ValueKey(first == 'category' ? 'rf-category-error' : 'rf-$first');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Element? field;
      void find(Element e) {
        if (field != null) return;
        e.widget.key == key ? field = e : e.visitChildren(find);
      }

      context.visitChildElements(find);
      if (field case final f?) Scrollable.ensureVisible(f, duration: AppMotion.normal, curve: AppMotion.curve, alignment: 0.1);
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    final cats = widget.section.categories.where((c) => c.isActive).toList();
    final e = validateServiceRequest(
      requireCategory: cats.isNotEmpty,
      categoryId: _categoryId,
      description: _description.text,
      address: _address.text,
      name: _name.text,
      phone: _phone.text,
      errCategory: context.t('request.categoryErr'),
      errDescription: context.t('request.descriptionErr'),
      errAddress: context.t('request.addressErr'),
      errVagueAddress: context.t('address.errVague'),
      errName: context.t('request.nameErr'),
      errPhone: phoneError(context, _phone.text) ?? '',
      hasPoint: _point != null,
      landmark: _landmark.text,
    );
    setState(() => _errors = e);
    if (e.isNotEmpty) {
      _revealError(e);
      showToast(context, context.t('request.checkFields'), tone: ToastTone.error);
      return;
    }

    final preferredTime = _timeOwn.text.trim().isNotEmpty
        ? _timeOwn.text.trim()
        : (_timeKey != null ? context.t('request.times.$_timeKey') : null);

    setState(() => _busy = true);
    try {
      final created = await ref.read(requestsRepoProvider).create(
        section: widget.section.slug,
        categoryId: _categoryId.isEmpty ? null : _categoryId,
        description: _description.text,
        address: _address.text,
        landmark: _landmark.text,
        lat: _point != null && _point!.isValid ? _point!.lat : null,
        lng: _point != null && _point!.isValid ? _point!.lng : null,
        preferredTime: preferredTime,
        name: _name.text,
        phone: _phone.text,
        photos: List.of(_photos),
      );
      if (!mounted) return;
      await ref.read(deliveryPrefsProvider.notifier).save(
        name: _name.text,
        phone: _phone.text,
        address: _address.text,
        landmark: _landmark.text,
      );
      if (!mounted) return;
      if (widget.onCreated != null) {
        widget.onCreated!(created);
      } else {
        context.push(AppRoutes.request(created.id));
      }
    } catch (err) {
      if (mounted) showToast(context, '${context.t('request.submitError')}: ${errorText(err)}', tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<CustomerProfile?>(sessionProvider, (_, next) => _prefill(next));

    final profile = ref.watch(sessionProvider);
    final usable = usableAddresses(profile?.addresses);
    final savedAddresses = usable.length > 1 ? usable : const <Address>[];
    final addressText = _address.text.trim();
    final needsAddressFix =
        addressText.isNotEmpty &&
        addressText == _autoAddress?.trim() &&
        !_errors.containsKey('address') &&
        !isUsablePlace(text: addressText, landmark: _landmark.text, hasPoint: _point != null);
    final cats = widget.section.categories.where((c) => c.isActive).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.lapisSoft, borderRadius: BorderRadius.circular(AppRadii.card)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: BrandIcon(LucideIcons.info, size: 18, color: AppColors.lapis),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(context.t('request.how'), style: AppText.text(size: 14, color: AppColors.lapis, height: 1.4)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (cats.isNotEmpty) ...[
                Text(context.t('request.category'), style: AppText.cardTitle),
                // Ошибка — над плитками: под ними её не видно за краем экрана.
                if (_errors['category'] != null) ...[
                  const SizedBox(height: 6),
                  Semantics(
                    liveRegion: true,
                    child: Text(_errors['category']!, key: const ValueKey('rf-category-error'), style: AppText.error),
                  ),
                ],
                const SizedBox(height: 10),
                _CategoryGrid(
                  categories: cats,
                  selectedId: _categoryId,
                  hasError: _errors.containsKey('category'),
                  onPick: (id) {
                    setState(() => _categoryId = id);
                    _clearError('category');
                  },
                ),
                const SizedBox(height: 18),
              ],
              AppTextField(
                key: const ValueKey('rf-description'),
                controller: _description,
                label: context.t('request.description'),
                placeholder: context.t('request.descriptionPlaceholder'),
                error: _errors['description'],
                multiline: true,
                minLines: 3,
                maxLines: 5,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => _clearError('description'),
              ),
              const SizedBox(height: 16),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: context.t('request.photos'), style: AppText.text(size: 14, weight: FontWeight.w500, color: AppColors.ink2)),
                    TextSpan(text: ' · ${context.t('request.optional')}', style: AppText.text(size: 13.5, color: AppColors.ink3)),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < _photos.length; i++)
                    _LocalPhotoTile(
                      path: _photos[i],
                      label: context.t('request.photoAlt', {'n': i + 1}),
                      removeLabel: context.t('request.removePhoto'),
                      onRemove: _busy ? null : () => setState(() => _photos.removeAt(i)),
                    ),
                  if (_photos.length < kMaxRequestPhotos)
                    _AddPhotoTile(label: context.t('request.addPhoto'), onTap: _busy ? null : _pickPhotos),
                ],
              ),
              const SizedBox(height: 6),
              Text(context.t('request.photosHint', {'max': kMaxRequestPhotos}), style: AppText.hint),
              const SizedBox(height: 18),
              if (savedAddresses.isNotEmpty) ...[
                Text(context.t('request.savedAddresses'), style: AppText.hint),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final a in savedAddresses)
                      _ChoiceChip(
                        label: a.chipLabel,
                        selected: _address.text.trim() == a.text.trim(),
                        onTap: () {
                          setState(() {
                            _address.text = a.text;
                            if ((a.landmark ?? '').trim().isNotEmpty) _landmark.text = a.landmark!.trim();
                            _point = a.hasPoint ? GeoPoint(lat: a.lat!, lng: a.lng!) : null;
                          });
                          _clearError('address');
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              if (needsAddressFix) ...[
                InfoBox.amber(key: const ValueKey('address-note'), icon: LucideIcons.mapPin, text: context.t('address.fixVague')),
                const SizedBox(height: 10),
              ],
              AppTextField(
                key: const ValueKey('rf-address'),
                controller: _address,
                label: context.t('request.address'),
                hint: context.t('request.addressHint'),
                error: _errors['address'],
                multiline: true,
                minLines: 2,
                maxLines: 3,
                maxLength: 300,
                autofillHints: const [AutofillHints.fullStreetAddress],
                onChanged: (_) {
                  _clearError('address');
                  setState(() {});
                },
              ),
              const SizedBox(height: 10),
              if (_point != null && _point!.isValid)
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                  decoration: BoxDecoration(color: AppColors.leafSoft, borderRadius: BorderRadius.circular(AppRadii.button)),
                  child: Row(
                    children: [
                      const BrandIcon(LucideIcons.mapPin, size: 16, color: AppColors.leaf),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          context.t('address.geoDone'),
                          style: AppText.text(size: 13.5, weight: FontWeight.w500, color: AppColors.leaf),
                        ),
                      ),
                      IconButton(
                        tooltip: context.t('address.geoRemove'),
                        onPressed: _busy ? null : () => setState(() => _point = null),
                        icon: const Icon(LucideIcons.x, size: 18, color: AppColors.leaf),
                      ),
                    ],
                  ),
                )
              else
                AppButton(
                  label: _locating ? context.t('address.geoLoading') : context.t('address.geo'),
                  icon: LucideIcons.mapPin,
                  variant: AppButtonVariant.outline,
                  size: AppButtonSize.md,
                  expand: true,
                  loading: _locating,
                  onPressed: _busy ? null : _detectLocation,
                ),
              const SizedBox(height: 14),
              AppTextField(
                key: const ValueKey('rf-landmark'),
                controller: _landmark,
                label: context.t('request.landmark'),
                labelNote: context.t('request.optional'),
                onChanged: (_) {
                  _clearError('address');
                  setState(() {});
                },
                placeholder: context.t('request.landmarkPlaceholder'),
                maxLength: 200,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 18),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: context.t('request.time'), style: AppText.cardTitle),
                    TextSpan(text: ' · ${context.t('request.optional')}', style: AppText.text(size: 13.5, color: AppColors.ink3)),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in _timeKeys)
                    _ChoiceChip(
                      label: context.t('request.times.$k'),
                      selected: _timeKey == k && _timeOwn.text.trim().isEmpty,
                      onTap: () => setState(() {
                        _timeKey = _timeKey == k ? null : k;
                        _timeOwn.clear();
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              AppTextField(
                controller: _timeOwn,
                label: context.t('request.timeOwn'),
                placeholder: context.t('request.timeOwnPlaceholder'),
                maxLength: 100,
                textInputAction: TextInputAction.next,
                onChanged: (v) {
                  if (v.trim().isNotEmpty && _timeKey != null) setState(() => _timeKey = null);
                },
              ),
              const SizedBox(height: 18),
              Text(context.t('request.contacts'), style: AppText.cardTitle),
              const SizedBox(height: 10),
              AppTextField(
                key: const ValueKey('rf-name'),
                controller: _name,
                label: context.t('request.name'),
                error: _errors['name'],
                maxLength: 100,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                textInputAction: TextInputAction.next,
                onChanged: (_) => _clearError('name'),
              ),
              const SizedBox(height: 14),
              AppTextField(
                key: const ValueKey('rf-phone'),
                controller: _phone,
                label: context.t('request.phone'),
                error: _errors['phone'],
                keyboardType: TextInputType.phone,
                autofillHints: const [AutofillHints.telephoneNumber],
                inputFormatters: [PhoneInputFormatter()],
                style: tabular(AppText.input),
                textInputAction: TextInputAction.done,
                onChanged: (_) => _clearError('phone'),
              ),
              const SizedBox(height: 20),
              AppButton(
                key: const ValueKey('rf-submit'),
                label: context.t('request.submit'),
                icon: LucideIcons.sendHorizontal,
                size: AppButtonSize.lg,
                expand: true,
                loading: _busy,
                onPressed: _submit,
              ),
              if (profile == null || !profile.hasPhone) ...[
                const SizedBox(height: 10),
                Text(context.t('request.note'), textAlign: TextAlign.center, style: AppText.hint),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({
    required this.categories,
    required this.selectedId,
    required this.hasError,
    required this.onPick,
  });

  final List<Category> categories;
  final String selectedId;
  final bool hasError;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < categories.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 8));
      final a = categories[i];
      final b = i + 1 < categories.length ? categories[i + 1] : null;
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _ServiceCategoryTile(
                  category: a,
                  selected: selectedId == a.id,
                  hasError: hasError,
                  onTap: () => onPick(a.id),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: b == null
                    ? const SizedBox.shrink()
                    : _ServiceCategoryTile(
                        category: b,
                        selected: selectedId == b.id,
                        hasError: hasError,
                        onTap: () => onPick(b.id),
                      ),
              ),
            ],
          ),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

class _ServiceCategoryTile extends StatelessWidget {
  const _ServiceCategoryTile({
    required this.category,
    required this.selected,
    required this.hasError,
    required this.onTap,
  });

  final Category category;
  final bool selected;
  final bool hasError;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final iconKey = _categoryIconKeys[category.slug] ?? 'wrench';
    final borderColor = selected ? AppColors.lapis : (hasError ? AppColors.pomegranate : AppColors.line);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.lapisSoft : AppColors.paper,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.button),
          side: BorderSide(color: borderColor, width: selected ? 1.5 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: Row(
              children: [
                SectionIconBadge(
                  iconKey: iconKey,
                  size: 36,
                  bg: selected ? AppColors.lapis : AppColors.surface2,
                  fg: selected ? Colors.white : AppColors.lapis,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    category.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.text(size: 13.5, weight: FontWeight.w600, color: selected ? AppColors.lapis : AppColors.ink, height: 1.2),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.lapis : AppColors.surface2,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 38),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.text(size: 13.5, weight: FontWeight.w600, color: selected ? Colors.white : AppColors.ink2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LocalPhotoTile extends StatelessWidget {
  const _LocalPhotoTile({required this.path, required this.label, required this.removeLabel, this.onRemove});

  final String path;
  final String label;
  final String removeLabel;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 80,
      height: 80,
      child: Stack(
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.thumb),
                border: Border.all(color: AppColors.line),
                color: AppColors.surface2,
              ),
              clipBehavior: Clip.antiAlias,
              child: Semantics(
                image: true,
                label: label,
                child: Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  cacheWidth: 240,
                  errorBuilder: (_, _, _) => const Icon(LucideIcons.imageOff, color: AppColors.ink3),
                ),
              ),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: Semantics(
              button: true,
              label: removeLabel,
              child: Material(
                color: AppColors.ink.withValues(alpha: 0.75),
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onRemove,
                  child: const SizedBox(width: 28, height: 28, child: Icon(LucideIcons.x, size: 14, color: Colors.white)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddPhotoTile extends StatelessWidget {
  const _AddPhotoTile({required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: AppColors.surface2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.thumb),
          side: const BorderSide(color: AppColors.lineStrong),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 108,
            height: 80,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const BrandIcon(LucideIcons.camera, size: 20, color: AppColors.ink2),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.text(size: 11.5, weight: FontWeight.w500, color: AppColors.ink2, height: 1.15),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
