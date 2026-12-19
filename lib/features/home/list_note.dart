import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/delivery_prefs.dart';
import '../../core/api/session.dart';
import '../../core/config.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/customer.dart';
import '../../data/models/order.dart';
import '../../data/repositories/lists_repo.dart';
import '../../data/repositories/profile_repo.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import '../chat/chat_controller.dart';
import '../orders/orders_providers.dart';

/// Источник фото для записки.
enum NotePhotoSource { camera, gallery }

/// Выбор фото: по умолчанию image_picker. Возвращает пути файлов (может быть пусто).
typedef NotePhotoPicker = Future<List<String>> Function(NotePhotoSource source, int limit);

Future<List<String>> _defaultPicker(NotePhotoSource source, int limit) async {
  final picker = ImagePicker();
  if (source == NotePhotoSource.camera) {
    final x = await picker.pickImage(source: ImageSource.camera, imageQuality: 85, maxWidth: 2400);
    return x == null ? const [] : [x.path];
  }
  if (limit <= 1) {
    final x = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 2400);
    return x == null ? const [] : [x.path];
  }
  final xs = await picker.pickMultiImage(imageQuality: 85, maxWidth: 2400, limit: limit);
  return xs.map((x) => x.path).toList();
}

/// «Записка» (бланк заказа): список текстом (строка — позиция) и/или фото записки, комментарий.
/// При [sendViaChat] отправляется в чат как список (`POST /chat/messages`, `asList: true`) и
/// открывает чат с оператором; иначе — напрямую `POST /lists`.
class ListNote extends ConsumerStatefulWidget {
  const ListNote({super.key, this.photoPicker, this.onSent, this.sendViaChat = false});

  /// Подмена выбора фото (тесты).
  final NotePhotoPicker? photoPicker;

  /// После отправки (по умолчанию — переход в чат при [sendViaChat] или на экран заказа).
  final ValueChanged<OrderView>? onSent;

  /// Отправлять бланк через чат (`POST /chat/messages`), чтобы он сразу появился в переписке.
  final bool sendViaChat;

  @override
  ConsumerState<ListNote> createState() => _ListNoteState();
}

class _ListNoteState extends ConsumerState<ListNote> {
  static const double _line = 38;
  static const double _fontSize = 18;

  final _text = TextEditingController();
  final _comment = TextEditingController();
  final _textFocus = FocusNode();
  final List<String> _photos = [];
  bool _showComment = false;
  bool _busy = false;
  String? _errorKey;

  /// Переопределённые получатель/адрес для текущего бланка (если пользователь нажал «Изменить»).
  _BlankDelivery? _deliveryOverride;

  @override
  void dispose() {
    _text.dispose();
    _comment.dispose();
    _textFocus.dispose();
    super.dispose();
  }

  Future<void> _editDelivery() async {
    final profile = ref.read(sessionProvider);
    final prefs = ref.read(deliveryPrefsProvider);
    final saved = profile?.addresses ?? const <Address>[];
    final current = _deliveryOverride;
    final initialName = current?.name ?? profile?.name ?? prefs.name ?? '';
    final knownPhone = current?.phone ??
        ((profile?.effectivePhoneFormatted ?? '').isNotEmpty
            ? profile!.effectivePhoneFormatted
            : (prefs.phone != null && prefs.phone!.isNotEmpty ? phoneMask(prefs.phone!) : '+992 '));
    final initialAddrId = current != null ? current.addressId : profile?.defaultAddress?.id;
    final initialDraft = current?.newAddress ??
        (initialAddrId == null && (prefs.address ?? '').isNotEmpty
            ? AddressDraft(text: prefs.address!, landmark: prefs.landmark ?? '')
            : const AddressDraft());

    final res = await showAppBottomSheet<_BlankDelivery>(
      context,
      title: context.t('blank.contactTitle'),
      builder: (_) => _BlankDeliverySheet(
        saved: saved,
        initialName: initialName,
        initialPhone: knownPhone,
        initialAddressId: initialAddrId,
        initialDraft: initialDraft,
      ),
    );
    if (res != null && mounted) {
      setState(() => _deliveryOverride = res);
    }
  }

  int get _photosLeft => AppConst.listPhotosMax - _photos.length;

  Future<void> _choosePhotos() async {
    if (_photosLeft <= 0) {
      showToast(context, context.t('app.flow.note.photoLimit', {'n': AppConst.listPhotosMax}));
      return;
    }
    final source = await showAppBottomSheet<NotePhotoSource>(
      context,
      title: context.t('note.photo'),
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _SourceTile(
            icon: LucideIcons.camera,
            label: ctx.t('app.flow.note.camera'),
            onTap: () => Navigator.of(ctx).pop(NotePhotoSource.camera),
          ),
          const SizedBox(height: 8),
          _SourceTile(
            icon: LucideIcons.images,
            label: ctx.t('app.flow.note.gallery'),
            onTap: () => Navigator.of(ctx).pop(NotePhotoSource.gallery),
          ),
        ],
      ),
    );
    if (source == null || !mounted) return;
    try {
      final picked = await (widget.photoPicker ?? _defaultPicker)(source, _photosLeft);
      if (!mounted || picked.isEmpty) return;
      final overflow = picked.length > _photosLeft;
      setState(() {
        _photos.addAll(picked.take(_photosLeft));
        _errorKey = null;
      });
      if (overflow) showToast(context, context.t('app.flow.note.photoLimit', {'n': AppConst.listPhotosMax}));
    } on PlatformException catch (_) {
      if (mounted) showToast(context, context.t('app.flow.note.pickError'), tone: ToastTone.error);
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final text = _text.text.trim();
    if (text.isEmpty && _photos.isEmpty) {
      setState(() => _errorKey = 'note.empty');
      _textFocus.requestFocus();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _errorKey = null;
    });
    try {
      final d = _deliveryOverride;
      final profile = ref.read(sessionProvider);
      final prefs = ref.read(deliveryPrefsProvider);
      final chosenId = d != null ? d.addressId : profile?.defaultAddress?.id;
      final newDraft = d?.newAddress;
      final newAddrText = newDraft != null ? newDraft.resolvedText(context) : (chosenId == null ? prefs.address : null);
      final newLandmark = newDraft != null ? newDraft.landmark : (chosenId == null ? prefs.landmark : null);
      final lat = newDraft != null && newDraft.hasPoint ? newDraft.point!.lat : null;
      final lng = newDraft != null && newDraft.hasPoint ? newDraft.point!.lng : null;

      if (widget.sendViaChat && widget.onSent == null) {
        // ТЗ v2: POST /lists кладёт список прямо в единый чат и принимает addressId / новый адрес / контакты.
        await ref.read(listsRepoProvider).sendList(
          text: text,
          comment: _showComment ? _comment.text : null,
          photos: List.of(_photos),
          name: d?.name,
          phone: d?.phone,
          addressId: chosenId,
          address: chosenId == null ? newAddrText : null,
          landmark: chosenId == null ? newLandmark : null,
          lat: chosenId == null ? lat : null,
          lng: chosenId == null ? lng : null,
        );
        if (!mounted) return;
        setState(() {
          _text.clear();
          _comment.clear();
          _photos.clear();
          _showComment = false;
          _deliveryOverride = null;
          _busy = false;
        });
        ref.invalidate(lastOrderProvider);
        ref.invalidate(chatControllerProvider);
        unawaited(ref.read(profileRepoProvider).me().then((_) {}, onError: (_) {}));
        showToast(context, context.t('app.account.chat.listSent'), tone: ToastTone.success);
        context.go(AppRoutes.home);
      } else {
        final order = await ref
            .read(listsRepoProvider)
            .sendList(text: text, comment: _showComment ? _comment.text : null, photos: List.of(_photos));
        if (!mounted) return;
        setState(() {
          _text.clear();
          _comment.clear();
          _photos.clear();
          _showComment = false;
          _busy = false;
        });
        ref.invalidate(lastOrderProvider);
        if (widget.onSent != null) {
          widget.onSent!(order);
        } else {
          context.go(AppRoutes.order(order.id));
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showToast(context, errorText(e), tone: ToastTone.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final noteStyle = AppText.text(size: _fontSize, color: AppColors.ink, height: _line / _fontSize);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            decoration: BoxDecoration(
              color: AppColors.paper,
              borderRadius: BorderRadius.circular(AppRadii.note),
              border: Border.all(color: AppColors.line),
              boxShadow: AppShadows.note,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 22, 20, 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Flexible(
                        flex: 3,
                        child: Text(
                          context.t('note.title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.hand(size: 26, height: 1),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        flex: 2,
                        child: Text(
                          context.t('note.lineHint'),
                          textAlign: TextAlign.end,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.hand(size: 19, color: AppColors.ink3, height: 1),
                        ),
                      ),
                    ],
                  ),
                ),
                // Разлинованное поле с красной линией полей.
                Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(painter: _LinedPaperPainter(line: _line, top: 4, marginX: 14)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 4, 20, 0),
                      child: TextField(
                        key: const ValueKey('list-note-text'),
                        controller: _text,
                        focusNode: _textFocus,
                        minLines: 5,
                        maxLines: null,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.newline,
                        textCapitalization: TextCapitalization.sentences,
                        inputFormatters: [LengthLimitingTextInputFormatter(AppConst.listTextMax)],
                        style: noteStyle,
                        strutStyle: StrutStyle(fontSize: _fontSize, height: _line / _fontSize, forceStrutHeight: true),
                        cursorColor: AppColors.lapis,
                        onChanged: (_) {
                          if (_errorKey != null) setState(() => _errorKey = null);
                        },
                        decoration: InputDecoration(
                          isCollapsed: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                          hintText: context.t('note.placeholder'),
                          hintMaxLines: 5,
                          hintStyle: noteStyle.copyWith(color: AppColors.ink3.withValues(alpha: 0.6)),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_photos.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 14, 20, 0),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < _photos.length; i++)
                          _PhotoThumb(
                            key: ValueKey(_photos[i]),
                            path: _photos[i],
                            label: context.t('note.photoAlt', {'n': i + 1}),
                            removeLabel: context.t('note.removePhoto'),
                            onRemove: _busy ? null : () => setState(() => _photos.removeAt(i)),
                          ),
                      ],
                    ),
                  ),
                if (_showComment)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                    child: TextField(
                      key: const ValueKey('list-note-comment'),
                      controller: _comment,
                      autofocus: true,
                      maxLength: AppConst.listCommentMax,
                      style: AppText.input,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: context.t('note.commentPlaceholder'),
                        labelText: context.t('note.comment'),
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                        suffixIcon: IconButton(
                          tooltip: context.t('app.flow.note.hideComment'),
                          icon: const Icon(LucideIcons.x, size: 18),
                          onPressed: () => setState(() {
                            _comment.clear();
                            _showComment = false;
                          }),
                        ),
                      ),
                    ),
                  ),
                if (_errorKey != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 10, 20, 0),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(context.t(_errorKey!), style: AppText.text(size: 14, color: AppColors.pomegranate, height: 1.35)),
                    ),
                  ),
                _SavedDeliveryBanner(
                  deliveryOverride: _deliveryOverride,
                  onEdit: widget.sendViaChat ? _editDelivery : null,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, box) {
                          final photo = AppButton(
                            label: context.t('note.photo'),
                            icon: LucideIcons.camera,
                            variant: AppButtonVariant.outline,
                            expand: true,
                            onPressed: _busy || _photosLeft <= 0 ? null : _choosePhotos,
                          );
                          final comment = AppButton(
                            label: context.t('note.addComment'),
                            icon: LucideIcons.messageSquarePlus,
                            variant: AppButtonVariant.ghost,
                            expand: true,
                            onPressed: _busy ? null : () => setState(() => _showComment = true),
                          );
                          if (_showComment) return photo;
                          // На узких экранах и с крупным системным шрифтом подписи
                          // не помещаются в две колонки, поэтому кнопки идут друг под другом.
                          final scale = MediaQuery.textScalerOf(context).scale(1);
                          if (box.maxWidth < 360 * scale) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [photo, const SizedBox(height: 8), comment],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(child: photo),
                              const SizedBox(width: 8),
                              Expanded(child: comment),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      AppButton(
                        key: const ValueKey('list-note-submit'),
                        label: context.t('note.submit'),
                        icon: LucideIcons.sendHorizontal,
                        size: AppButtonSize.lg,
                        expand: true,
                        loading: _busy,
                        onPressed: _submit,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Апрельковая «липкая лента» сверху.
          Positioned(
            top: -12,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: Transform.rotate(
                  angle: -2 * math.pi / 180,
                  child: Container(
                    width: 112,
                    height: 28,
                    decoration: BoxDecoration(
                      color: AppColors.apricot.withValues(alpha: 0.8),
                      boxShadow: const [BoxShadow(color: Color(0x1A17203A), blurRadius: 2, offset: Offset(0, 1))],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LinedPaperPainter extends CustomPainter {
  const _LinedPaperPainter({required this.line, required this.top, required this.marginX});

  final double line;
  final double top;
  final double marginX;

  @override
  void paint(Canvas canvas, Size size) {
    final rule = Paint()
      ..color = AppColors.lineStrong
      ..strokeWidth = 1;
    for (var y = top + line - 0.5; y <= size.height; y += line) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), rule);
    }
    final margin = Paint()
      ..color = AppColors.pomegranate.withValues(alpha: 0.25)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(marginX, 0), Offset(marginX, size.height), margin);
  }

  @override
  bool shouldRepaint(covariant _LinedPaperPainter old) => old.line != line || old.top != top || old.marginX != marginX;
}

class _PhotoThumb extends StatelessWidget {
  const _PhotoThumb({super.key, required this.path, required this.label, required this.removeLabel, this.onRemove});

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

class _BlankDelivery {
  const _BlankDelivery({this.name, this.phone, this.addressId, this.newAddress});

  final String? name;
  final String? phone;
  final String? addressId;
  final AddressDraft? newAddress;
}

class _BlankDeliverySheet extends StatefulWidget {
  const _BlankDeliverySheet({
    required this.saved,
    required this.initialName,
    required this.initialPhone,
    required this.initialAddressId,
    required this.initialDraft,
  });

  final List<Address> saved;
  final String initialName;
  final String initialPhone;
  final String? initialAddressId;
  final AddressDraft initialDraft;

  @override
  State<_BlankDeliverySheet> createState() => _BlankDeliverySheetState();
}

class _BlankDeliverySheetState extends State<_BlankDeliverySheet> {
  late final _name = TextEditingController(text: widget.initialName);
  late final _phone = TextEditingController(text: widget.initialPhone.isNotEmpty ? widget.initialPhone : '+992 ');
  late String? _selectedId = widget.saved.any((a) => a.id == widget.initialAddressId) ? widget.initialAddressId : null;
  late AddressDraft _draft = widget.initialDraft;
  String? _nameErr;
  String? _phoneErr;
  String? _addrErr;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    String? ne;
    String? pe;
    String? ae;
    if (name.isNotEmpty && name.length < 2) ne = context.t('blank.errName');
    if (phone.replaceAll(RegExp(r'\D'), '').length > 3 && !phoneValid(phone)) pe = context.t('blank.errPhone');
    if (_selectedId == null) {
      ae = _draft.validate(context, requireCustomLabel: false);
    }
    setState(() {
      _nameErr = ne;
      _phoneErr = pe;
      _addrErr = ae;
    });
    if (ne != null || pe != null || ae != null) return;
    Navigator.of(context).pop(
      _BlankDelivery(
        name: name.isEmpty ? null : name,
        phone: phoneValid(phone) ? phone : null,
        addressId: _selectedId,
        newAddress: _selectedId == null ? _draft : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          controller: _name,
          label: context.t('blank.name'),
          error: _nameErr,
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() => _nameErr = null),
        ),
        const SizedBox(height: 12),
        AppTextField(
          controller: _phone,
          label: context.t('blank.phone'),
          error: _phoneErr,
          keyboardType: TextInputType.phone,
          inputFormatters: [PhoneInputFormatter()],
          style: tabular(AppText.input),
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() => _phoneErr = null),
        ),
        const SizedBox(height: 14),
        AddressChoice(
          saved: widget.saved,
          selectedId: _selectedId,
          onSelect: (id) => setState(() {
            _selectedId = id;
            _addrErr = null;
          }),
          draft: _draft,
          onDraftChanged: (d) => setState(() {
            _draft = d;
            _addrErr = null;
          }),
          error: _addrErr,
        ),
        const SizedBox(height: 16),
        AppButton(
          size: AppButtonSize.lg,
          label: context.t('account.save'),
          expand: true,
          onPressed: _save,
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _SavedDeliveryBanner extends ConsumerWidget {
  const _SavedDeliveryBanner({this.deliveryOverride, this.onEdit});

  final _BlankDelivery? deliveryOverride;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(sessionProvider);
    final prefs = ref.watch(deliveryPrefsProvider);
    final saved = profile?.addresses ?? const <Address>[];

    String address = '';
    if (deliveryOverride != null) {
      if (deliveryOverride!.addressId != null) {
        address = saved.where((a) => a.id == deliveryOverride!.addressId).firstOrNull?.chipLabel ?? '';
      } else if (deliveryOverride!.newAddress != null) {
        address = deliveryOverride!.newAddress!.resolvedText(context);
      }
    } else {
      address = (profile?.defaultAddress?.chipLabel ?? prefs.address ?? '').trim();
    }

    final rawPhone = (deliveryOverride?.phone ?? '').isNotEmpty
        ? deliveryOverride!.phone!
        : ((profile?.effectivePhoneFormatted ?? '').isNotEmpty
              ? profile!.effectivePhoneFormatted
              : (profile?.effectivePhone != null
                    ? phoneMask(profile!.effectivePhone!)
                    : (prefs.phone != null && prefs.phone!.isNotEmpty ? phoneMask(prefs.phone!) : '')));
    final name = (deliveryOverride?.name ?? profile?.name ?? prefs.name ?? '').trim();
    if (address.isEmpty && rawPhone.isEmpty) return const SizedBox.shrink();
    final parts = [if (name.isNotEmpty) name, if (address.isNotEmpty) address, if (rawPhone.isNotEmpty) rawPhone];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.button),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: BrandIcon(LucideIcons.mapPin, size: 16, color: AppColors.lapis),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    context.t('app.account.chat.blankPrefilled'),
                    style: AppText.text(size: 12.5, weight: FontWeight.w600, color: AppColors.ink2),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    parts.join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: tabular(AppText.text(size: 13.5, color: AppColors.ink, height: 1.35)),
                  ),
                ],
              ),
            ),
            if (onEdit != null || profile != null) ...[
              const SizedBox(width: 6),
              AppButton(
                label: context.t('app.account.chat.blankChange'),
                variant: AppButtonVariant.ghost,
                size: AppButtonSize.sm,
                onPressed: onEdit ?? () => context.push(AppRoutes.addresses),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return Material(
      color: AppColors.surface2,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: AppColors.surface, shape: BoxShape.circle),
                child: BrandIcon(icon, size: 20, color: AppColors.lapis),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(label, style: AppText.text(size: 15.5, weight: FontWeight.w500)),
              ),
              const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink3),
            ],
          ),
        ),
      ),
    );
  }
}
