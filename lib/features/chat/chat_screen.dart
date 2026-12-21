import 'dart:async';
import 'dart:io' show File;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/delivery_prefs.dart';
import '../../core/api/session.dart';
import '../../core/audio/voice_service.dart';
import '../../core/config.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/storage.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/chat.dart';
import '../../data/models/order.dart';
import '../../data/models/settings.dart';
import '../../data/repositories/lists_repo.dart';
import '../../data/repositories/settings_repo.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import '../orders/orders_providers.dart';
import 'chat_controller.dart';
import 'chat_widgets.dart';

/// Чат с оператором — главный экран (`/`) и прямой переход (`/chat?orderId=`).
class ChatScreen extends ConsumerWidget {
  const ChatScreen({super.key, this.orderId, this.isRootTab = false});

  /// Заказ, из которого открыли чат (контекст; сервер сам связывает сообщения с активным заказом).
  final String? orderId;

  /// Корневая вкладка (главный экран): логотип в шапке, без кнопки «Назад».
  final bool isRootTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chat = ref.watch(chatControllerProvider);
    final work = chat.value?.work;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !isRootTab,
        toolbarHeight: isRootTab ? 64 : kToolbarHeight,
        titleSpacing: isRootTab ? AppSpacing.page : 0,
        title: _ChatTitle(work: work, isRootTab: isRootTab),
        actions: [
          // Звонок оператору — фича в разработке: кнопка уже на месте, по тапу — «скоро».
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.page - 4),
            child: AppIconButton(
              icon: LucideIcons.phone,
              variant: AppButtonVariant.soft,
              tooltip: context.t('app.account.chat.call'),
              onPressed: () => showToast(context, context.t('app.account.chat.callSoon')),
            ),
          ),
        ],
      ),
      body: AsyncValueView<ChatState>(
        value: chat,
        onRetry: () => ref.invalidate(chatControllerProvider),
        error: (e) => Center(
          child: SingleChildScrollView(
            child: ErrorView(error: e, onRetry: () => ref.invalidate(chatControllerProvider)),
          ),
        ),
        data: (s) => (s.started && !s.needsOnboarding)
            ? _ChatBody(state: s, isRootTab: isRootTab)
            : _StartForm(state: s, isRootTab: isRootTab),
      ),
    );
  }
}

/// Та же подборка прислана ещё раз позже — у более раннего сообщения живую карточку не показываем.
bool isStaleSelection(List<ChatMessage> all, int index) {
  final m = all[index];
  final token = m.meta?.isSelection == true ? m.meta!.token : null;
  if (token == null) return false;
  for (var j = index + 1; j < all.length; j++) {
    if (all[j].meta?.isSelection == true && all[j].meta?.token == token) return true;
  }
  return false;
}

/// Текст «когда ответим»: chat.opens.{opensDay} {time}.
String chatWhenText(BuildContext context, WorkStatus work) {
  final at = work.opensAt;
  if (at == null || at.isEmpty) return context.t('chat.opens.later', {'time': ''}).trim();
  return context.t('chat.opens.${work.opensDay ?? 'later'}', {'time': at});
}

class _ChatTitle extends StatelessWidget {
  const _ChatTitle({required this.work, required this.isRootTab});

  final WorkStatus? work;
  final bool isRootTab;

  @override
  Widget build(BuildContext context) {
    final off = work != null && !work!.isOpen;
    final color = off ? AppColors.amber : AppColors.leaf;
    return Row(
      children: [
        if (isRootTab)
          const LogoMark(size: 36)
        else
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(color: AppColors.lapisSoft, shape: BoxShape.circle),
            child: const BrandIcon(LucideIcons.messagesSquare, size: 20, color: AppColors.lapis),
          ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(context.t('chat.title'), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.cardTitle),
              if (work != null)
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        off ? context.t('chat.willAnswer', {'when': chatWhenText(context, work!)}) : context.t('chat.online'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.text(size: 12.5, color: color),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Форма знакомства (ТЗ v2): имя, телефон без SMS и адрес (метка, текст, ориентир, точка на карте).
/// Сохраняется один раз в профиль через `POST /chat/start`, чтобы подставляться в каждый заказ.
class _StartForm extends ConsumerStatefulWidget {
  const _StartForm({required this.state, required this.isRootTab});

  final ChatState state;
  final bool isRootTab;

  @override
  ConsumerState<_StartForm> createState() => _StartFormState();
}

class _StartFormState extends ConsumerState<_StartForm> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late AddressDraft _address;
  String? _addressError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final p = ref.read(sessionProvider);
    final prefs = ref.read(deliveryPrefsProvider);
    _name = TextEditingController(text: widget.state.name ?? p?.name ?? prefs.name ?? '');
    final knownPhone = (p?.effectivePhoneFormatted ?? '').isNotEmpty
        ? p!.effectivePhoneFormatted
        : (widget.state.phone ?? prefs.phone);
    _phone = TextEditingController(text: knownPhone != null && knownPhone.isNotEmpty ? phoneMask(knownPhone) : '+992 ');
    final savedAddr = p?.defaultAddress ?? widget.state.addresses.firstOrNull;
    _address = AddressDraft(
      text: savedAddr?.text ?? prefs.address ?? '',
      landmark: savedAddr?.landmark ?? prefs.landmark ?? '',
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final profile = ref.read(sessionProvider);
    final hasVerifiedPhone = profile?.hasPhone ?? false;
    final hasOrderPhone = profile?.hasOrderPhone ?? false;
    final hasSavedAddress = (profile?.addresses.isNotEmpty ?? false) || widget.state.addresses.isNotEmpty;
    final name = _name.text.trim();
    final needContact = !hasOrderPhone || (profile?.name ?? '').trim().isEmpty;

    if (needContact && (name.length < 2 || (!hasVerifiedPhone && !phoneValid(_phone.text)))) {
      showToast(context, context.t('chat.startError'), tone: ToastTone.error);
      return;
    }

    if (!hasSavedAddress) {
      final addrErr = _address.validate(context);
      if (addrErr != null) {
        setState(() => _addressError = addrErr);
        showToast(context, addrErr, tone: ToastTone.error);
        return;
      }
    }

    setState(() {
      _busy = true;
      _addressError = null;
    });
    try {
      final addressInput = hasSavedAddress ? null : _address.toInput(context, isDefault: true);
      final resolvedAddress = addressInput?.text;
      final resolvedLandmark = addressInput?.landmark;
      await ref.read(chatControllerProvider.notifier).start(
        name: name.isEmpty ? null : name,
        phone: hasVerifiedPhone && !phoneValid(_phone.text) ? null : _phone.text,
        address: addressInput,
      );
      await ref.read(deliveryPrefsProvider.notifier).save(
        name: name.isEmpty ? null : name,
        phone: phoneValid(_phone.text) ? _phone.text : profile?.effectivePhone,
        address: resolvedAddress,
        landmark: resolvedLandmark,
      );
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(sessionProvider);
    final hasVerifiedPhone = profile?.hasPhone ?? false;
    final hasOrderPhone = profile?.hasOrderPhone ?? false;
    final hasName = (profile?.name ?? '').trim().isNotEmpty;
    final showContact = !hasOrderPhone || !hasName;
    final hasSavedAddress = (profile?.addresses.isNotEmpty ?? false) || widget.state.addresses.isNotEmpty;
    final deliveryFee = ref.watch(publicSettingsProvider).value?.deliveryFee;
    final bottomPad = 20.0 + MediaQuery.paddingOf(context).bottom;

    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(20, 20, 20, bottomPad),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: (c.maxHeight - 20 - bottomPad).clamp(0, double.infinity)),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ChatHowItWorksCard(deliveryFee: deliveryFee),
              const SizedBox(height: 18),
              Text(context.t('chat.hello'), style: AppText.note.copyWith(height: 1.1)),
              const SizedBox(height: 8),
              Text(context.t('chat.intro'), style: AppText.text(size: 15, color: AppColors.ink2, height: 1.45)),
              const SizedBox(height: 4),
              Text(context.t('app.account.chat.onboardNoSms'), style: AppText.hint),
              const SizedBox(height: 18),
              if (showContact) ...[
                AppTextField(
                  controller: _name,
                  label: context.t('chat.name'),
                  enabled: !_busy,
                  maxLength: 80,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  controller: _phone,
                  label: context.t('chat.phone'),
                  enabled: !_busy && !hasVerifiedPhone,
                  keyboardType: TextInputType.phone,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  inputFormatters: [PhoneInputFormatter()],
                  style: tabular(AppText.input),
                  textInputAction: hasSavedAddress ? TextInputAction.done : TextInputAction.next,
                  onSubmitted: hasSavedAddress ? (_) => _start() : null,
                ),
                const SizedBox(height: 14),
              ],
              if (!hasSavedAddress) ...[
                AddressFields(
                  value: _address,
                  error: _addressError,
                  enabled: !_busy,
                  onChanged: (d) => setState(() {
                    _address = d;
                    if (_addressError != null) _addressError = null;
                  }),
                  onSubmitted: _start,
                ),
                const SizedBox(height: 20),
              ] else if (showContact)
                const SizedBox(height: 6),
              AppButton(
                label: context.t('chat.start'),
                size: AppButtonSize.lg,
                icon: LucideIcons.messageCircle,
                expand: true,
                loading: _busy,
                onPressed: _start,
              ),
              const SizedBox(height: 8),
              AppButton(
                label: context.t('app.account.chat.fillBlank'),
                icon: LucideIcons.notebookPen,
                variant: AppButtonVariant.ghost,
                size: AppButtonSize.md,
                expand: true,
                onPressed: _busy ? null : () => context.go(AppRoutes.blank),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Карточка «Как это работает» в 3 шага над анкетой знакомства.
class _ChatHowItWorksCard extends StatelessWidget {
  const _ChatHowItWorksCard({this.deliveryFee});

  final double? deliveryFee;

  @override
  Widget build(BuildContext context) {
    final lang = context.lang.code;
    return Semantics(
      container: true,
      label: context.t('chat.how.title'),
      child: AppCard(
        key: const ValueKey('chat-how-it-works'),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.t('chat.how.title'), style: AppText.cardTitle),
            const SizedBox(height: 8),
            for (var n = 1; n <= 3; n++) ...[
              if (n > 1) const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: AppColors.lapis, shape: BoxShape.circle),
                    child: Text(
                      '$n',
                      style: tabular(AppText.text(size: 12, weight: FontWeight.w700, color: Colors.white, height: 1)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Text(context.t('chat.how.s$n'), style: AppText.bodySm.copyWith(color: AppColors.ink, height: 1.35)),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Text(
              deliveryFee != null ? context.t('chat.how.note', {'fee': money(deliveryFee, lang)}) : context.t('chat.how.notePay'),
              style: AppText.hint,
            ),
          ],
        ),
      ),
    );
  }
}

/// Лента + композер с быстрыми действиями (написать список, повтор прошлого заказа, помощь с адресом, каталог) и голосовыми.
class _ChatBody extends ConsumerStatefulWidget {
  const _ChatBody({required this.state, required this.isRootTab});

  final ChatState state;
  final bool isRootTab;

  @override
  ConsumerState<_ChatBody> createState() => _ChatBodyState();
}

/// Ключ флага «подсказку про голосовые клиент уже видел».
const String _kVoiceHintSeenKey = 'ydm.voiceHintSeen';

class _ChatBodyState extends ConsumerState<_ChatBody> {
  final _scroll = ScrollController();
  final _text = TextEditingController();
  final _inputFocus = FocusNode();
  final _picker = ImagePicker();
  final List<XFile> _photos = [];
  bool _editingHint = false;
  bool _busy = false;
  bool _repeating = false;
  bool _recording = false;
  bool _voiceHint = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  String? _listOrderId;

  @override
  void initState() {
    super.initState();
    _voiceHint = ref.read(sharedPreferencesProvider).getBool(_kVoiceHintSeenKey) != true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(chatUnreadCountProvider.notifier).reset();
    });
  }

  void _hideVoiceHint() {
    if (!_voiceHint) return;
    setState(() => _voiceHint = false);
    unawaited(ref.read(sharedPreferencesProvider).setBool(_kVoiceHintSeenKey, true));
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _scroll.dispose();
    _text.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _ChatBody old) {
    super.didUpdateWidget(old);
    if (widget.state.messages.length != old.state.messages.length) {
      _scrollToBottom();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(chatUnreadCountProvider.notifier).reset();
      });
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      // Лента перевёрнута: низ = 0.
      _scroll.animateTo(0, duration: AppMotion.slow, curve: AppMotion.curve);
    });
  }

  void _focusForEdit() {
    setState(() => _editingHint = true);
    _inputFocus.requestFocus();
    _scrollToBottom();
  }

  bool get _hasDraft => _text.text.trim().isNotEmpty || _photos.isNotEmpty;
  bool get _canSend => !_busy && _hasDraft;

  Future<void> _pick() async {
    final remaining = AppConst.listPhotosMax - _photos.length;
    if (remaining <= 0) {
      showToast(context, context.t('app.account.chat.photosMax', {'n': AppConst.listPhotosMax}));
      return;
    }
    final source = await showAppBottomSheet<ImageSource>(
      context,
      title: context.t('chat.attach'),
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppButton(
            label: ctx.t('app.account.chat.camera'),
            icon: LucideIcons.camera,
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.lg,
            onPressed: () => Navigator.of(ctx).pop(ImageSource.camera),
          ),
          const SizedBox(height: 10),
          AppButton(
            label: ctx.t('app.account.chat.gallery'),
            icon: LucideIcons.images,
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.lg,
            onPressed: () => Navigator.of(ctx).pop(ImageSource.gallery),
          ),
        ],
      ),
    );
    if (source == null || !mounted) return;
    try {
      List<XFile> picked;
      if (source == ImageSource.camera || remaining == 1) {
        final f = await _picker.pickImage(source: source, imageQuality: 85, maxWidth: 2048, maxHeight: 2048);
        picked = f == null ? const [] : [f];
      } else {
        picked = await _picker.pickMultiImage(imageQuality: 85, maxWidth: 2048, maxHeight: 2048, limit: remaining);
      }
      if (!mounted || picked.isEmpty) return;
      final over = picked.length > remaining;
      setState(() => _photos.addAll(picked.take(remaining)));
      if (over) showToast(context, context.t('app.account.chat.photosMax', {'n': AppConst.listPhotosMax}));
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    }
  }

  Future<void> _send() async {
    if (!_canSend) return;
    setState(() => _busy = true);
    try {
      final r = await ref
          .read(chatControllerProvider.notifier)
          .send(text: _text.text, photos: _photos.map((f) => f.path).toList());
      if (!mounted) return;
      setState(() {
        _text.clear();
        _photos.clear();
        _editingHint = false;
        if (r.isList && r.orderId != null) _listOrderId = r.orderId;
      });
      if (r.isList) {
        ref.invalidate(lastOrderProvider);
        showToast(context, context.t('app.account.chat.listSent'), tone: ToastTone.success);
      }
      _scrollToBottom();
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startVoice() async {
    if (_busy || _recording) return;
    _hideVoiceHint();
    FocusScope.of(context).unfocus();
    // Паузим воспроизведение других голосовых перед записью.
    unawaited(ref.read(voicePlayerProvider.notifier).stop());
    final status = await ref.read(voiceRecorderProvider).start();
    if (!mounted) return;
    if (status == VoiceStartStatus.denied) {
      showToast(context, context.t('app.account.chat.voiceDenied'), tone: ToastTone.error);
      return;
    }
    if (status == VoiceStartStatus.failed) {
      showToast(context, context.t('app.account.chat.voiceFailed'), tone: ToastTone.error);
      return;
    }
    setState(() {
      _recording = true;
      _recordSeconds = 0;
    });
    _recordTimer?.cancel();
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_recording) return;
      final next = _recordSeconds + 1;
      setState(() => _recordSeconds = next);
      if (next >= kMaxVoiceSeconds) {
        showToast(context, context.t('app.account.chat.voiceLimit'));
        unawaited(_sendVoice());
      }
    });
  }

  Future<void> _cancelVoice() async {
    _recordTimer?.cancel();
    _recordTimer = null;
    if (mounted) {
      setState(() {
        _recording = false;
        _recordSeconds = 0;
      });
    }
    await ref.read(voiceRecorderProvider).cancel();
  }

  Future<void> _sendVoice() async {
    if (!_recording || _busy) return;
    _recordTimer?.cancel();
    _recordTimer = null;
    final duration = _recordSeconds;
    setState(() {
      _recording = false;
      _recordSeconds = 0;
    });
    final path = await ref.read(voiceRecorderProvider).stop();
    if (!mounted) return;
    if (path == null || path.isEmpty || duration < 1) {
      if (path != null && path.isNotEmpty) {
        unawaited(File(path).delete().then((_) {}, onError: (_) {}));
      }
      showToast(context, context.t('app.account.chat.voiceTooShort'));
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(chatControllerProvider.notifier).send(voicePath: path, voiceDuration: duration);
      if (!mounted) return;
      _scrollToBottom();
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    } finally {
      unawaited(File(path).delete().then((_) {}, onError: (_) {}));
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _repeatLast({required int orderNumber, String? fallbackOrderId}) async {
    if (_repeating || _busy) return;
    final ok = await showConfirmDialog(
      context,
      icon: LucideIcons.rotateCcw,
      title: context.t('app.account.chat.repeatConfirmTitle', {'n': orderNumber}),
      text: context.t('app.account.chat.repeatConfirmText'),
      confirmLabel: context.t('order.repeat'),
      danger: false,
    );
    if (!ok || !mounted) return;
    setState(() => _repeating = true);
    try {
      final created = widget.state.lastOrder != null
          ? await ref.read(chatControllerProvider.notifier).repeatLast()
          : await ref.read(listsRepoProvider).repeatOrder(fallbackOrderId!);
      if (!mounted) return;
      setState(() => _listOrderId = created.id);
      ref.invalidate(lastOrderProvider);
      if (widget.state.lastOrder == null) ref.invalidate(chatControllerProvider);
      showToast(context, context.t('app.account.chat.repeatDone'), tone: ToastTone.success);
    } on ApiException catch (e) {
      if (mounted) {
        showToast(context, e.status == 404 ? context.t('app.account.chat.repeatNone') : e.message, tone: ToastTone.error);
      }
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _repeating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final work = s.work;
    final off = work != null && !work.isOpen;
    final messages = s.messages;

    // Приоритет: `GET /chat → lastOrder` (только выполненные DELIVERED/CLOSED); фолбэк для старого API/тестов.
    final chatLast = s.lastOrder != null && s.lastOrder!.canRepeat ? s.lastOrder : null;
    final fallbackLast = chatLast == null ? ref.watch(lastOrderProvider).value : null;
    final repeatableFallback = fallbackLast != null &&
            fallbackLast.canRepeat &&
            (fallbackLast.status == OrderStatus.delivered || fallbackLast.status == OrderStatus.closed)
        ? fallbackLast
        : null;
    final repeatNumber = chatLast?.number ?? repeatableFallback?.number;

    return Column(
      children: [
        if (off)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(color: AppColors.amberSoft, borderRadius: BorderRadius.circular(AppRadii.button)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: BrandIcon(LucideIcons.clock, size: 16, color: AppColors.amber),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.t('chat.offHoursBanner', {'when': chatWhenText(context, work)}),
                    style: AppText.text(size: 13, color: AppColors.amber, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: messages.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      context.t('chat.empty'),
                      textAlign: TextAlign.center,
                      style: AppText.text(size: 14.5, color: AppColors.ink3, height: 1.45),
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _scroll,
                  reverse: true,
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  itemCount: messages.length,
                  itemBuilder: (context, i) {
                    final idx = messages.length - 1 - i;
                    final m = messages[idx];
                    return Padding(
                      key: ValueKey(m.id),
                      padding: const EdgeInsets.only(top: 10),
                      child: Align(
                        alignment: m.isMine ? Alignment.centerRight : Alignment.centerLeft,
                        child: ChatBubble(
                          message: m,
                          inlineSelection: true,
                          staleSelection: isStaleSelection(messages, idx),
                          isLast: idx == messages.length - 1,
                          onOpenSelection: (token) => context.push(AppRoutes.selection(token)),
                          onOpenOrder: (id) => context.go(AppRoutes.order(id)),
                          onOpenRequest: (id) => context.push(AppRoutes.request(id)),
                          onEditSelection: _focusForEdit,
                          onOpenImage: (urls, index) => ImageViewerScreen.open(context, urls, index),
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (_listOrderId != null)
          _ListOrderBanner(onOpen: () => context.go(AppRoutes.order(_listOrderId!)), onClose: () => setState(() => _listOrderId = null)),
        _Composer(
          controller: _text,
          focusNode: _inputFocus,
          photos: _photos,
          editingHint: _editingHint,
          busy: _busy,
          repeating: _repeating,
          recording: _recording,
          showVoiceHint: _voiceHint,
          recordSeconds: _recordSeconds,
          hasDraft: _hasDraft,
          canSend: _canSend,
          hasSafeBottom: !widget.isRootTab,
          onChanged: () => setState(() {}),
          onDismissVoiceHint: _hideVoiceHint,
          onOpenBlank: () => context.go(AppRoutes.blank),
          onOpenCatalog: () => context.go(AppRoutes.catalog),
          // «Помощь с адресом» — клиент сам выбирает «Где я?» или «Как найти место?».
          onWhereAmI: (s.addressHelp ?? '').isEmpty
              ? null
              : () => context.push(AppRoutes.section(s.addressHelp!)),
          onRepeatLast: repeatNumber == null
              ? null
              : () => _repeatLast(orderNumber: repeatNumber, fallbackOrderId: repeatableFallback?.id),
          onAttach: _busy || _recording ? null : _pick,
          onRemovePhoto: (i) => setState(() => _photos.removeAt(i)),
          onStartVoice: _busy ? null : _startVoice,
          onCancelVoice: _cancelVoice,
          onSendVoice: _sendVoice,
          onSend: _send,
        ),
      ],
    );
  }
}

class _ListOrderBanner extends StatelessWidget {
  const _ListOrderBanner({required this.onOpen, required this.onClose});

  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
      decoration: BoxDecoration(color: AppColors.leafSoft, borderRadius: BorderRadius.circular(AppRadii.button)),
      child: Row(
        children: [
          const BrandIcon(LucideIcons.circleCheck, size: 18, color: AppColors.leaf),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.t('app.account.chat.listSent'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.text(size: 13.5, weight: FontWeight.w500, color: AppColors.leaf),
            ),
          ),
          TextButton(
            onPressed: onOpen,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.leaf,
              textStyle: AppText.text(size: 13.5, weight: FontWeight.w700),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(44, 40),
            ),
            child: Text(context.t('app.account.chat.openOrder')),
          ),
          IconButton(
            tooltip: context.t('common.close'),
            onPressed: onClose,
            icon: const Icon(LucideIcons.x, size: 18, color: AppColors.leaf),
          ),
        ],
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.photos,
    required this.editingHint,
    required this.busy,
    required this.repeating,
    required this.recording,
    required this.showVoiceHint,
    required this.recordSeconds,
    required this.hasDraft,
    required this.canSend,
    required this.hasSafeBottom,
    required this.onChanged,
    required this.onDismissVoiceHint,
    required this.onOpenBlank,
    required this.onOpenCatalog,
    this.onWhereAmI,
    required this.onRepeatLast,
    required this.onAttach,
    required this.onRemovePhoto,
    required this.onStartVoice,
    required this.onCancelVoice,
    required this.onSendVoice,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final List<XFile> photos;
  final bool editingHint;
  final bool busy;
  final bool repeating;
  final bool recording;
  final bool showVoiceHint;
  final int recordSeconds;
  final bool hasDraft;
  final bool canSend;
  final bool hasSafeBottom;
  final VoidCallback onChanged;
  final VoidCallback onDismissVoiceHint;
  final VoidCallback onOpenBlank;
  final VoidCallback onOpenCatalog;
  final VoidCallback? onWhereAmI;
  final VoidCallback? onRepeatLast;
  final VoidCallback? onAttach;
  final ValueChanged<int> onRemovePhoto;
  final VoidCallback? onStartVoice;
  final VoidCallback onCancelVoice;
  final VoidCallback onSendVoice;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final hintText = editingHint ? context.t('app.account.chat.editHint') : context.t('chat.listPlaceholder');

    final content = Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (photos.isNotEmpty && !recording) ...[
            SizedBox(
              height: 64,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(top: 4, right: 4),
                itemCount: photos.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) => _Thumb(file: photos[i], onRemove: () => onRemovePhoto(i)),
              ),
            ),
            const SizedBox(height: 4),
            Text(context.t('chat.photosAttached', {'count': photos.length}), style: AppText.text(size: 12.5, color: AppColors.ink3)),
            const SizedBox(height: 6),
          ],
          if (!recording) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _QuickPill(
                  icon: LucideIcons.notebookPen,
                  label: context.t('app.account.chat.fillBlank'),
                  onTap: busy ? null : onOpenBlank,
                ),
                if (onRepeatLast != null)
                  _QuickPill(
                    icon: LucideIcons.rotateCcw,
                    label: context.t('app.account.chat.repeatLast'),
                    loading: repeating,
                    onTap: (busy || repeating) ? null : onRepeatLast,
                  ),
                if (onWhereAmI != null)
                  _QuickPill(
                    key: const ValueKey('chat-where-am-i'),
                    icon: LucideIcons.mapPin,
                    label: context.t('chat.whereAmI'),
                    onTap: busy ? null : onWhereAmI,
                  ),
                _QuickPill(
                  icon: LucideIcons.layoutGrid,
                  label: context.t('app.account.chat.catalog'),
                  onTap: busy ? null : onOpenCatalog,
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (showVoiceHint) ...[
              Container(
                key: const ValueKey('chat-voice-hint'),
                padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                decoration: BoxDecoration(
                  color: AppColors.lapisSoft,
                  borderRadius: BorderRadius.circular(AppRadii.button),
                ),
                child: Row(
                  children: [
                    const BrandIcon(LucideIcons.mic, size: 16, color: AppColors.lapis),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.t('app.account.chat.voiceHint'),
                        style: AppText.text(size: 13, color: AppColors.ink, height: 1.35),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('chat-voice-hint-close'),
                      tooltip: context.t('app.account.chat.voiceHintClose'),
                      visualDensity: VisualDensity.compact,
                      onPressed: onDismissVoiceHint,
                      icon: const Icon(LucideIcons.x, size: 16, color: AppColors.ink3),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
          if (recording)
            _RecordingBar(seconds: recordSeconds, onCancel: onCancelVoice, onSend: onSendVoice)
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                AppIconButton(icon: LucideIcons.imagePlus, tooltip: context.t('chat.attach'), onPressed: onAttach),
                const SizedBox(width: 4),
                Expanded(
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    minLines: 1,
                    maxLines: 5,
                    maxLength: AppConst.listTextMax,
                    buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    onChanged: (_) => onChanged(),
                    style: AppText.text(size: 15, height: 1.35),
                    decoration: InputDecoration(
                      hintText: hintText,
                      filled: true,
                      fillColor: AppColors.surface2,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: const BorderSide(color: AppColors.lapisSoft, width: 2),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                // Микрофон виден всегда — и когда в поле уже есть текст.
                _VoiceButton(onPressed: onStartVoice),
                if (hasDraft || busy) ...[
                  const SizedBox(width: 6),
                  _SendButton(busy: busy, enabled: canSend, onPressed: onSend),
                ],
              ],
            ),
        ],
      ),
    );

    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final floatingGap = !hasSafeBottom && bottomInset > 0 ? bottomInset + 8.0 : 0.0;
    final bar = DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(
          top: const BorderSide(color: AppColors.line),
          bottom: floatingGap > 0 ? const BorderSide(color: AppColors.line) : BorderSide.none,
        ),
      ),
      child: hasSafeBottom ? SafeArea(top: false, child: content) : content,
    );
    if (floatingGap > 0) {
      return Padding(
        padding: EdgeInsets.only(bottom: floatingGap),
        child: bar,
      );
    }
    return bar;
  }
}

class _RecordingBar extends StatelessWidget {
  const _RecordingBar({required this.seconds, required this.onCancel, required this.onSend});

  final int seconds;
  final VoidCallback onCancel;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        AppIconButton(
          key: const ValueKey('voice-cancel-btn'),
          icon: LucideIcons.x,
          variant: AppButtonVariant.danger,
          tooltip: context.t('app.account.chat.voiceCancel'),
          onPressed: onCancel,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: AppColors.pomegranateSoft,
              borderRadius: BorderRadius.circular(23),
            ),
            child: Row(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: const BoxDecoration(color: AppColors.pomegranate, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.t('app.account.chat.voiceRecording'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.text(size: 14, weight: FontWeight.w500, color: AppColors.pomegranate),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${formatDuration(seconds)} / ${formatDuration(kMaxVoiceSeconds)}',
                  style: tabular(AppText.text(size: 13.5, weight: FontWeight.w600, color: AppColors.pomegranate)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Semantics(
          button: true,
          label: context.t('app.account.chat.voiceSend'),
          child: Tooltip(
            message: context.t('app.account.chat.voiceSend'),
            child: Material(
              key: const ValueKey('voice-send-btn'),
              color: AppColors.lapis,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onSend,
                child: const SizedBox(
                  width: 46,
                  height: 46,
                  child: Center(child: Icon(LucideIcons.sendHorizontal, size: 20, color: Colors.white)),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _VoiceButton extends StatelessWidget {
  const _VoiceButton({this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: context.t('app.account.chat.voice'),
      child: Tooltip(
        message: context.t('app.account.chat.voice'),
        child: Material(
          key: const ValueKey('chat-voice-btn'),
          color: AppColors.lapisSoft,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: const SizedBox(
              width: 46,
              height: 46,
              child: Center(child: BrandIcon(LucideIcons.mic, size: 20, color: AppColors.lapis)),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickPill extends StatelessWidget {
  const _QuickPill({
    super.key,
    required this.icon,
    required this.label,
    this.loading = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final bool loading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const fg = AppColors.ink2;
    return Semantics(
      button: true,
      child: Material(
        color: AppColors.surface2,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading)
                  const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
                else
                  BrandIcon(icon, size: 15, color: fg),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.text(size: 12.5, weight: FontWeight.w600, color: fg),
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

class _SendButton extends StatelessWidget {
  const _SendButton({required this.busy, required this.enabled, required this.onPressed});

  final bool busy;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: context.t('chat.send'),
      child: Tooltip(
        message: context.t('chat.send'),
        child: AnimatedOpacity(
          duration: AppMotion.fast,
          opacity: enabled || busy ? 1 : 0.5,
          child: Material(
            color: AppColors.lapis,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: enabled ? onPressed : null,
              child: SizedBox(
                width: 46,
                height: 46,
                child: Center(
                  child: busy
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(LucideIcons.sendHorizontal, size: 20, color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.file, required this.onRemove});

  final XFile file;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.thumb),
          child: kIsWeb
              ? Image.network(file.path, width: 56, height: 56, fit: BoxFit.cover)
              : Image.file(File(file.path), width: 56, height: 56, fit: BoxFit.cover, cacheWidth: 168),
        ),
        Positioned(
          top: -6,
          right: -6,
          child: Semantics(
            button: true,
            label: context.t('app.account.chat.removePhoto'),
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: AppColors.ink,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.surface, width: 2),
                ),
                child: const Icon(LucideIcons.x, size: 12, color: Colors.white),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
