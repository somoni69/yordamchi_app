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
import '../../core/i18n/i18n.dart';
import '../../core/realtime/live_refresh.dart';
import '../../core/storage.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/chat.dart';
import '../../data/models/order.dart';
import '../../data/models/settings.dart';
import '../../data/repositories/chat_repo.dart';
import '../../data/repositories/lists_repo.dart';
import '../../data/repositories/profile_repo.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import '../home/contact_draft.dart';
import '../home/contact_sheet.dart';
import '../orders/addition_sheet.dart';
import '../orders/cancel_order.dart';
import '../orders/orders_providers.dart';
import '../orders/repeat_order.dart';
import 'agree_intent.dart';
import 'cancel_intent.dart';
import 'chat_controller.dart';
import 'chat_widgets.dart';

/// Чат с оператором — вкладка (`/messages`) и прямой переход поверх вкладок (`/chat?orderId=`).
class ChatScreen extends ConsumerWidget {
  const ChatScreen({super.key, this.orderId, this.draft, this.isRootTab = false});

  /// Заказ, из которого открыли чат (контекст; сервер сам связывает сообщения с активным заказом).
  final String? orderId;

  /// Заготовка в поле ввода: «По заявке №…» со страницы заявки.
  final String? draft;

  /// Корневая вкладка: логотип в шапке, без кнопки «Назад».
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
        // Чат открыт всем: имя и телефон спросит шторка при первом сообщении. Поле списка — на главной.
        data: (s) => _ChatBody(state: s, isRootTab: isRootTab, draft: draft),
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

String _capitalize(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Клиент просит отменить: заказы, которые ещё можно отменить. Сайту их присылает сервер, для приложения узнаём сами.
List<OrderRef> _cancelRequest(ChatMessage m, List<OrderListItem> orders) {
  if (m.meta?.kind == 'cancel') return m.meta!.orders;
  if (m.meta != null || (m.orderId ?? '').isNotEmpty || !wantsCancel(m.text)) return const [];
  return [for (final o in orders) if (o.status.isCancellable) (id: o.id, number: o.number)];
}

/// Клиент пишет «да», а заказ ждёт подтверждения. Сайту такие заказы присылает сервер, для приложения узнаём сами:
/// какие ждут — из «Моих заказов», ссылка — из сообщения «Заказ готов, проверьте».
List<AgreeRef> _agreeRequest(ChatMessage m, List<ChatMessage> messages, List<OrderListItem> orders) {
  if (m.meta?.kind == 'agree') return m.meta!.agree;
  final waiting = [for (final o in orders) if (o.status == OrderStatus.awaitingClient) o];
  if (waiting.isEmpty || m.meta != null || (m.orderId ?? '').isNotEmpty || !saysYes(m.text, [for (final o in waiting) o.number])) return const [];
  return [
    for (final o in waiting)
      if (messages.where((x) => (x.meta?.isSelection ?? false) && (x.meta!.orderId ?? x.orderId) == o.id).lastOrNull case final x?) (id: o.id, token: x.meta!.token!),
  ];
}

/// Лента + композер с быстрыми действиями (написать список, повтор прошлого заказа, помощь с адресом, каталог) и голосовыми.
class _ChatBody extends ConsumerStatefulWidget {
  const _ChatBody({required this.state, required this.isRootTab, this.draft});

  final ChatState state;
  final bool isRootTab;
  final String? draft;

  @override
  ConsumerState<_ChatBody> createState() => _ChatBodyState();
}

/// Ключ флага «подсказку про голосовые клиент уже видел».
const String _kVoiceHintSeenKey = 'ydm.voiceHintSeen';

class _ChatBodyState extends ConsumerState<_ChatBody> with LiveRefresh {
  final _scroll = ScrollController();
  late final _text = TextEditingController(text: widget.draft);
  final _inputFocus = FocusNode();
  final _picker = ImagePicker();
  final List<XFile> _photos = [];
  bool _busy = false;
  bool _repeating = false;
  bool _recording = false;

  /// Микрофон включается: второе нажатие не начинает вторую запись
  bool _startingVoice = false;
  bool _voiceHint = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  String? _listOrderId;

  @override
  void initState() {
    super.initState();
    // Держим сервис записи, пока открыт экран: без слушателя он удалился бы, пока ждём разрешение на микрофон.
    ref.listenManual(voiceRecorderProvider, (_, _) {});
    // Подсказка — один раз: показали и сразу запомнили, при следующем открытии чата её нет.
    final prefs = ref.read(sharedPreferencesProvider);
    _voiceHint = prefs.getBool(_kVoiceHintSeenKey) != true;
    if (_voiceHint) unawaited(prefs.setBool(_kVoiceHintSeenKey, true));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(chatUnreadCountProvider.notifier).reset();
    });
  }

  @override
  void liveRefresh() => ref.read(chatControllerProvider.notifier).refresh();

  void _hideVoiceHint() {
    if (_voiceHint) setState(() => _voiceHint = false);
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

  /// Имя и телефон (для списка нового клиента — ещё и адрес) спрашиваем шторкой до первого сообщения.
  Future<bool> _ensureContact({bool list = false}) async {
    final profile = ref.read(sessionProvider);
    final s = widget.state;
    final res = await showContactSheet(
      context,
      needAddress: list,
      initialName: s.name ?? profile?.name,
      initialPhone: s.phone ?? profile?.effectivePhoneFormatted,
      savedAddresses: s.addresses,
      submitLabel: list ? null : context.t('chat.send'),
    );
    if (res == null || !mounted) return false;
    // точка и ориентир — в профиль: заказ возьмёт адрес оттуда
    await ref.read(chatControllerProvider.notifier).start(name: res.name, phone: res.phone, address: res.toAddressInput(context));
    if (res.addressId != null) await ref.read(profileRepoProvider).updateAddress(res.addressId!, null, isDefault: true);
    if (!mounted) return false;
    ref.read(contactDraftProvider).clear();
    await ref.read(deliveryPrefsProvider.notifier).save(name: res.name, phone: res.phone);
    return mounted;
  }

  bool get _contactKnown =>
      isContactKnown(ref.read(sessionProvider), fallbackName: widget.state.name, fallbackPhone: widget.state.phone, needAddress: false);

  /// Станет ли сообщение заказом: фото — да, про текст знает сервер (то же правило). Не узнали — обычное сообщение.
  Future<bool> _becomesOrder(String text) async {
    if (_photos.isNotEmpty) return true;
    if (text.isEmpty) return false;
    try {
      return await ref.read(chatRepoProvider).isList(text);
    } catch (_) {
      return false;
    }
  }

  Future<void> _send() async {
    if (!_canSend) return;
    setState(() => _busy = true);
    try {
      final text = _text.text.trim();
      final photos = _photos.map((f) => f.path).toList();
      bool? list;
      if (!_contactKnown) {
        list = await _becomesOrder(text);
        if (!mounted || !await _ensureContact(list: list) || !mounted) return;
      }
      // Прежний заказ не доставлен, а в сообщении товары: к нему или новый — второй заказ молча не создаём.
      final open = await fetchOpenOrder(ref);
      if (open != null) list ??= await _becomesOrder(text);
      if (!mounted) return;
      final answer = await askOpenOrder(context, list == true ? open : null);
      if (answer == null || !mounted) return;
      final addTo = answer.addTo;
      if (addTo != null) {
        await ref.read(listsRepoProvider).sendList(text: text, photos: photos, addToOrderId: addTo.id);
        await ref.read(chatControllerProvider.notifier).refresh();
        if (!mounted) return;
        _sent();
        ref.invalidate(myOrdersProvider);
        return;
      }
      // показали «Отправить список» или «Новый заказ» — значит, это и будет заказ
      final r = await ref.read(chatControllerProvider.notifier).send(text: text, asList: list == true, photos: photos);
      if (!mounted) return;
      _sent(orderId: r.isList ? r.orderId : null);
      if (r.isList) {
        ref.invalidate(myOrdersProvider);
        showToast(context, context.t('app.account.chat.listSent'), tone: ToastTone.success);
      }
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _sent({String? orderId}) {
    setState(() {
      _text.clear();
      _photos.clear();
      if (orderId != null) _listOrderId = orderId;
    });
    _scrollToBottom();
  }

  Future<void> _cancelOrder(OrderRef o) => cancelOrderWithConfirm(context, ref, id: o.id, number: o.number);

  Future<void> _startVoice() async {
    if (_busy || _recording || _startingVoice) return;
    _startingVoice = true;
    _hideVoiceHint();
    FocusScope.of(context).unfocus();
    // Паузим воспроизведение других голосовых перед записью.
    unawaited(ref.read(voicePlayerProvider.notifier).stop());
    final status = await ref.read(voiceRecorderProvider).start();
    _startingVoice = false;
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
      if (!_contactKnown && !await _ensureContact()) return;
      if (!mounted) return;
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

  /// Прошлый заказ — в список на главной: заказ создаётся, только когда клиент сам нажмёт «Отправить».
  Future<void> _repeatLast(String orderId) async {
    if (_repeating || _busy) return;
    setState(() => _repeating = true);
    await openRepeatInList(context, ref, orderId);
    if (mounted) setState(() => _repeating = false);
  }

  /// Голосовое может быть вопросом: говорим, что его послушают и когда ответят. Обещанные минуты прошли — не обещаем.
  String? _voiceNote(ChatMessage m, bool off) {
    if (!m.attachments.any((a) => a.isAudio)) return null;
    if (off) return context.t('chat.voiceHandedLater', {'when': chatWhenText(context, widget.state.work!)});
    final min = widget.state.answerMin ?? 0;
    final sent = m.createdAt;
    if (min <= 0 || sent == null || DateTime.now().difference(sent).inMinutes >= min) return null;
    return context.t('chat.voiceHanded', {'count': min});
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final work = s.work;
    final off = work != null && !work.isOpen;
    final messages = s.messages;
    final cancelled = cancelledOrders(messages);
    final lastMine = messages.lastIndexWhere((m) => m.isMine);
    // Оператор закрыл обращение (например, позвонил) — подпись «ответит здесь» больше не нужна.
    final waitingAt = s.waiting == false ? -1 : unansweredIndex(messages);
    final handed = off ? _capitalize(context.t('chat.willAnswer', {'when': chatWhenText(context, work)})) : context.t('chat.handed');
    final asksCancel = lastMine >= 0 ? _cancelRequest(messages[lastMine], ref.watch(myOrdersProvider).value ?? const []) : const <OrderRef>[];

    final agrees = lastMine >= 0 ? _agreeRequest(messages[lastMine], messages, ref.watch(myOrdersProvider).value ?? const []) : const <AgreeRef>[];

    // Приоритет: `GET /chat → lastOrder` (только выполненные DELIVERED/CLOSED); фолбэк для старого API/тестов.
    final chatLast = s.lastOrder != null && s.lastOrder!.canRepeat ? s.lastOrder : null;
    final fallbackLast = chatLast == null ? ref.watch(lastOrderProvider).value : null;
    final repeatableFallback = fallbackLast != null &&
            fallbackLast.canRepeat &&
            (fallbackLast.status == OrderStatus.delivered || fallbackLast.status == OrderStatus.closed)
        ? fallbackLast
        : null;
    final repeatId = chatLast?.id ?? repeatableFallback?.id;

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
                          cancelled: cancelled.contains(m.meta?.orderId),
                          note: idx == waitingAt ? (_voiceNote(m, off) ?? handed) : null,
                          // кнопка — под последним сообщением: дальше разговор ушёл, и она бы только мешала
                          cancelOrders: idx == lastMine ? [for (final o in asksCancel) if (!cancelled.contains(o.id)) o] : const [],
                          onCancelOrder: _cancelOrder,
                          agreeOrders: idx == lastMine ? [for (final o in agrees) if (!cancelled.contains(o.id)) o] : const [],
                          deliveryFee: s.deliveryFee,
                          onOpenSelection: (token) => context.push(AppRoutes.selection(token)),
                          onOpenOrder: (id) => context.go(AppRoutes.order(id)),
                          onOpenRequest: (id) => context.push(AppRoutes.request(id)),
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
          busy: _busy,
          repeating: _repeating,
          recording: _recording,
          showVoiceHint: _voiceHint,
          recordSeconds: _recordSeconds,
          hasDraft: _hasDraft,
          canSend: _canSend,
          hasSafeBottom: !widget.isRootTab,
          onChanged: () => setState(() => _voiceHint = false),
          onDismissVoiceHint: _hideVoiceHint,
          onOpenBlank: () => context.go(AppRoutes.home),
          onOpenCatalog: () => context.go(AppRoutes.catalog),
          // «Помощь с адресом» — клиент сам выбирает «Где я?» или «Как найти место?».
          onWhereAmI: (s.addressHelp ?? '').isEmpty
              ? null
              : () => context.push(AppRoutes.section(s.addressHelp!)),
          onRepeatLast: repeatId == null ? null : () => _repeatLast(repeatId),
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
    final hintText = context.t('chat.listPlaceholder');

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
          // Подсказка один раз занимает место быстрых кнопок: переписка не сжимается.
          if (!recording)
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
            ] else ...[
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
