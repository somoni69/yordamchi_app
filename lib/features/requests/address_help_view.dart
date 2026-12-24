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
import 'places_search.dart';
import 'request_form.dart';

/// Не больше 3 фото к заявке «Помощь с адресом» (зеркало backend `MAX_ADDRESS_PHOTOS`).
const int kMaxAddressPhotos = 3;

Future<List<String>> _defaultAddressPhotoPicker(RequestPhotoSource source, int limit) async {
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

/// Валидация формы «Помощи с адресом». Ключи: `destination`, `description`, `name`, `phone`.
Map<String, String> validateAddressRequest({
  required AddressKind kind,
  required String destination,
  required String description,
  required bool hasPoint,
  required String name,
  required String phone,
  required String errDestination,
  required String errDescription,
  required String errName,
  required String errPhone,
}) {
  final e = <String, String>{};
  if (kind == AddressKind.findPlace && destination.trim().length < 3) {
    e['destination'] = errDestination;
  }
  if (kind == AddressKind.whereAmI && !hasPoint && description.trim().length < 3) {
    e['description'] = errDescription;
  }
  if (name.trim().length < 2) e['name'] = errName;
  if (!phoneValid(phone)) e['phone'] = errPhone;
  return e;
}

/// Раздел «Помощь с адресом» (`form == 'ADDRESS'`):
/// выбор «Где я нахожусь?» / «Как найти место?», форма заявки (бесплатно) и справочник мест.
class AddressHelpView extends ConsumerStatefulWidget {
  const AddressHelpView({
    super.key,
    required this.sectionSlug,
    this.initialKind,
    this.photoPicker,
    this.onCreated,
  });

  final String sectionSlug;
  final AddressKind? initialKind;
  final RequestPhotoPicker? photoPicker;
  final ValueChanged<ServiceRequest>? onCreated;

  @override
  ConsumerState<AddressHelpView> createState() => _AddressHelpViewState();
}

class _AddressHelpViewState extends ConsumerState<AddressHelpView> {
  final _formKey = GlobalKey();
  final _destination = TextEditingController();
  final _destFocus = FocusNode();
  final _description = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController(text: '+992 ');
  String? _autoName;
  String? _autoPhone;

  AddressKind? _kind;
  GeoPoint? _point;
  bool _locating = false;
  final List<String> _photos = [];
  Map<String, String> _errors = const {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _kind = widget.initialKind;
    _prefill(ref.read(sessionProvider));
    // Имя и телефон могли поменять на другом устройстве — тихо освежаем профиль.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ref.read(sessionProvider) == null) return;
      unawaited(ref.read(profileRepoProvider).me().then((_) {}, onError: (_) {}));
    });
  }

  @override
  void didUpdateWidget(covariant AddressHelpView old) {
    super.didUpdateWidget(old);
    if (old.initialKind != widget.initialKind && widget.initialKind != null) {
      setState(() {
        _kind = widget.initialKind;
        _errors = const {};
      });
    }
  }

  @override
  void dispose() {
    _destination.dispose();
    _destFocus.dispose();
    _description.dispose();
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
  }

  void _selectKind(AddressKind next) {
    if (_kind == next) return;
    setState(() {
      _kind = next;
      _errors = const {};
    });
  }

  void _handleNotFound(String query) {
    setState(() {
      _kind = AddressKind.findPlace;
      if (query.trim().isNotEmpty) _destination.text = query.trim();
      _errors = Map.of(_errors)..remove('destination');
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _formKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx, duration: AppMotion.normal, curve: AppMotion.curve, alignment: 0.1);
      }
      _destFocus.requestFocus();
    });
  }

  void _clearError(String key) {
    if (_errors.containsKey(key)) setState(() => _errors = Map.of(_errors)..remove(key));
  }

  Future<void> _detectLocation() async {
    if (_locating || _busy) return;
    setState(() => _locating = true);
    try {
      final res = await ref.read(locationServiceProvider).getCurrentPosition();
      if (!mounted) return;
      if (res.isOk) {
        setState(() => _point = res.point);
        _clearError('description');
        showToast(context, context.t('addr.geoDone'), tone: ToastTone.success);
      } else {
        final key = switch (res.error) {
          GeoError.denied => 'addr.geoDenied',
          GeoError.unsupported => 'addr.geoUnsupported',
          _ => 'addr.geoFailed',
        };
        showToast(context, context.t(key), tone: ToastTone.error);
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  int get _photosLeft => kMaxAddressPhotos - _photos.length;

  Future<void> _pickPhotos() async {
    if (_photosLeft <= 0) {
      showToast(context, context.t('request.photosMax', {'max': kMaxAddressPhotos}));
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
      final picked = await (widget.photoPicker ?? _defaultAddressPhotoPicker)(source, _photosLeft);
      if (!mounted || picked.isEmpty) return;
      final overflow = picked.length > _photosLeft;
      setState(() => _photos.addAll(picked.take(_photosLeft)));
      if (overflow) showToast(context, context.t('request.photosMax', {'max': kMaxAddressPhotos}));
    } on PlatformException catch (_) {
      if (mounted) showToast(context, context.t('app.flow.note.pickError'), tone: ToastTone.error);
    }
  }

  Future<void> _submit() async {
    final kind = _kind;
    if (_busy || kind == null) return;
    FocusScope.of(context).unfocus();
    final hasPoint = _point != null && _point!.isValid;
    final e = validateAddressRequest(
      kind: kind,
      destination: _destination.text,
      description: _description.text,
      hasPoint: hasPoint,
      name: _name.text,
      phone: _phone.text,
      errDestination: context.t('addr.destinationErr'),
      errDescription: context.t('addr.seenErr'),
      errName: context.t('request.nameErr'),
      errPhone: phoneError(context, _phone.text) ?? '',
    );
    setState(() => _errors = e);
    if (e.isNotEmpty) {
      showToast(context, context.t('request.checkFields'), tone: ToastTone.error);
      return;
    }

    setState(() => _busy = true);
    try {
      final created = await ref.read(requestsRepoProvider).create(
        section: widget.sectionSlug,
        addressKind: kind,
        destination: kind == AddressKind.findPlace ? _destination.text : null,
        description: _description.text,
        lat: hasPoint ? _point!.lat : null,
        lng: hasPoint ? _point!.lng : null,
        name: _name.text,
        phone: _phone.text,
        photos: List.of(_photos),
      );
      if (!mounted) return;
      await ref.read(deliveryPrefsProvider.notifier).save(name: _name.text, phone: _phone.text);
      if (!mounted) return;
      if (widget.onCreated != null) {
        widget.onCreated!(created);
      } else {
        context.push(AppRoutes.request(created.id));
      }
    } catch (err) {
      if (mounted) showToast(context, '${context.t('addr.submitError')}: ${errorText(err)}', tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<CustomerProfile?>(sessionProvider, (_, next) => _prefill(next));

    final where = _kind == AddressKind.whereAmI;
    final hasPoint = _point != null && _point!.isValid;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.lapisSoft, borderRadius: BorderRadius.circular(AppRadii.card)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppBadge(label: context.t('addr.free'), tone: BadgeTone.leaf),
              const SizedBox(height: 8),
              Text(context.t('addr.intro'), style: AppText.text(size: 14, color: AppColors.lapis, height: 1.4)),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(context.t('addr.pick'), style: AppText.cardTitle),
        const SizedBox(height: 10),
        _KindCard(
          key: const ValueKey('addr-kind-where'),
          art: Art.mapPin,
          title: context.t('addr.where'),
          hint: context.t('addr.whereHint'),
          selected: _kind == AddressKind.whereAmI,
          onTap: () => _selectKind(AddressKind.whereAmI),
        ),
        const SizedBox(height: 10),
        _KindCard(
          key: const ValueKey('addr-kind-find'),
          art: Art.search,
          title: context.t('addr.find'),
          hint: context.t('addr.findHint'),
          selected: _kind == AddressKind.findPlace,
          onTap: () => _selectKind(AddressKind.findPlace),
        ),
        if (_kind != null) ...[
          const SizedBox(height: 16),
          SectionCard(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (where) ...[
                  Text(context.t('addr.myPoint'), style: AppText.text(size: 14, weight: FontWeight.w500, color: AppColors.ink2)),
                  const SizedBox(height: 8),
                  _GeoBlock(
                    hasPoint: hasPoint,
                    locating: _locating,
                    busy: _busy,
                    doneLabel: context.t('addr.geoDone'),
                    onDetect: _detectLocation,
                    onClear: () => setState(() => _point = null),
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    key: const ValueKey('af-description'),
                    controller: _description,
                    label: context.t('addr.seen'),
                    hint: context.t('addr.seenHint'),
                    placeholder: context.t('addr.seenPlaceholder'),
                    error: _errors['description'],
                    multiline: true,
                    minLines: 3,
                    maxLines: 5,
                    maxLength: 2000,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => _clearError('description'),
                  ),
                ] else ...[
                  AppTextField(
                    key: const ValueKey('af-destination'),
                    controller: _destination,
                    focusNode: _destFocus,
                    label: context.t('addr.destination'),
                    placeholder: context.t('addr.destinationPlaceholder'),
                    error: _errors['destination'],
                    maxLength: 300,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => _clearError('destination'),
                  ),
                  const SizedBox(height: 14),
                  AppTextField(
                    key: const ValueKey('af-description'),
                    controller: _description,
                    label: context.t('addr.known'),
                    labelNote: context.t('request.optional'),
                    placeholder: context.t('addr.knownPlaceholder'),
                    multiline: true,
                    minLines: 3,
                    maxLines: 5,
                    maxLength: 2000,
                    textCapitalization: TextCapitalization.sentences,
                  ),
                  const SizedBox(height: 14),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: context.t('addr.myPoint'),
                          style: AppText.text(size: 14, weight: FontWeight.w500, color: AppColors.ink2),
                        ),
                        TextSpan(text: ' · ${context.t('request.optional')}', style: AppText.text(size: 13.5, color: AppColors.ink3)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  _GeoBlock(
                    hasPoint: hasPoint,
                    locating: _locating,
                    busy: _busy,
                    doneLabel: context.t('addr.geoDone'),
                    onDetect: _detectLocation,
                    onClear: () => setState(() => _point = null),
                  ),
                ],
                const SizedBox(height: 16),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: context.t('request.photos'),
                        style: AppText.text(size: 14, weight: FontWeight.w500, color: AppColors.ink2),
                      ),
                      TextSpan(
                        text: ' · ${context.t('request.optional')}',
                        style: AppText.text(size: 13.5, color: AppColors.ink3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < _photos.length; i++)
                      _PhotoTile(
                        path: _photos[i],
                        label: context.t('request.photoAlt', {'n': i + 1}),
                        removeLabel: context.t('request.removePhoto'),
                        onRemove: _busy ? null : () => setState(() => _photos.removeAt(i)),
                      ),
                    if (_photos.length < kMaxAddressPhotos)
                      _AddPhotoButton(label: context.t('request.addPhoto'), onTap: _busy ? null : _pickPhotos),
                  ],
                ),
                const SizedBox(height: 6),
                Text(context.t('addr.photosHint', {'max': kMaxAddressPhotos}), style: AppText.hint),
                const SizedBox(height: 18),
                Text(context.t('request.contacts'), style: AppText.cardTitle),
                const SizedBox(height: 10),
                AppTextField(
                  key: const ValueKey('af-name'),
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
                  key: const ValueKey('af-phone'),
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
                  key: const ValueKey('af-submit'),
                  label: context.t('addr.submit'),
                  icon: LucideIcons.sendHorizontal,
                  size: AppButtonSize.lg,
                  expand: true,
                  loading: _busy,
                  onPressed: _submit,
                ),
                const SizedBox(height: 10),
                Text(context.t('addr.note'), textAlign: TextAlign.center, style: AppText.hint),
              ],
            ),
          ),
        ],
        PlacesSearchSection(onNotFound: _handleNotFound),
      ],
    );
  }
}

class _KindCard extends StatelessWidget {
  const _KindCard({
    super.key,
    required this.art,
    required this.title,
    required this.hint,
    required this.selected,
    required this.onTap,
  });

  final String art;
  final String title;
  final String hint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.lapisSoft : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
          side: BorderSide(color: selected ? AppColors.lapis : AppColors.line, width: selected ? 1.5 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon3D(art, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppText.cardTitle.copyWith(color: selected ? AppColors.lapis : AppColors.ink),
                      ),
                      const SizedBox(height: 2),
                      Text(hint, style: AppText.bodySm),
                    ],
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

class _GeoBlock extends StatelessWidget {
  const _GeoBlock({
    required this.hasPoint,
    required this.locating,
    required this.busy,
    required this.doneLabel,
    required this.onDetect,
    required this.onClear,
  });

  final bool hasPoint;
  final bool locating;
  final bool busy;
  final String doneLabel;
  final VoidCallback onDetect;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    if (hasPoint) {
      return Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
        decoration: BoxDecoration(color: AppColors.leafSoft, borderRadius: BorderRadius.circular(AppRadii.button)),
        child: Row(
          children: [
            const BrandIcon(LucideIcons.mapPin, size: 16, color: AppColors.leaf),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                doneLabel,
                style: AppText.text(size: 13.5, weight: FontWeight.w500, color: AppColors.leaf),
              ),
            ),
            IconButton(
              tooltip: context.t('address.geoRemove'),
              onPressed: busy ? null : onClear,
              icon: const Icon(LucideIcons.x, size: 18, color: AppColors.leaf),
            ),
          ],
        ),
      );
    }
    return AppButton(
      key: const ValueKey('af-geo-btn'),
      label: locating ? context.t('address.geoLoading') : context.t('address.geo'),
      icon: LucideIcons.mapPin,
      variant: AppButtonVariant.outline,
      size: AppButtonSize.md,
      expand: true,
      loading: locating,
      onPressed: busy ? null : onDetect,
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.path, required this.label, required this.removeLabel, this.onRemove});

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

class _AddPhotoButton extends StatelessWidget {
  const _AddPhotoButton({required this.label, this.onTap});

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
