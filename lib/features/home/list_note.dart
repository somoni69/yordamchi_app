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
import '../../core/audio/voice_service.dart';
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
import '../chat/voice_tile.dart';
import '../orders/addition_sheet.dart';
import '../orders/orders_providers.dart';
import 'contact_draft.dart';
import 'contact_sheet.dart';
import 'item_count.dart';
import 'list_draft.dart';

export 'list_draft.dart' show appendDraftLine, kListDraftKey;

/// Одна строка со знаком вопроса — вопрос оператору, а не список: заказ не создаём.
bool isQuestionLine(String text) {
  final t = text.trim();
  return t.isNotEmpty && RegExp(r'\?\s*$').hasMatch(t) && !t.contains('\n');
}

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

/// Закреплённая «Отправить · 9 товаров»: то же действие, что у кнопки в записке. null — отправлять нечего.
typedef StickySend = ({String label, bool busy, VoidCallback onTap});

/// «Записка» (бланк заказа): список текстом (строка — позиция), фото и/или голосовое, комментарий.
/// Черновик ([listDraftProvider]) не пропадает при закрытии шторки или смене вкладки.
/// При [sendViaChat] отправляется в единый чат; если контакты/адрес ещё не указаны,
/// после нажатия «Отправить» открывается шторка [showContactSheet].
class ListNote extends ConsumerStatefulWidget {
  const ListNote({
    super.key,
    this.photoPicker,
    this.onSent,
    this.sendViaChat = false,
    this.initialAdd,
    this.submitLabel,
    this.showCommentButton = true,
    this.navigateToChatOnSend = true,
    this.savedAddresses = const [],
    this.fallbackName,
    this.fallbackPhone,
    this.submitKey,
    this.sticky,
  });

  /// Ключ кнопки отправки и куда сообщать о закреплённой: экран показывает её, когда обычной не видно ([ActionBarHost]).
  final GlobalKey? submitKey;
  final ValueNotifier<StickySend?>? sticky;

  /// Подмена выбора фото (тесты).
  final NotePhotoPicker? photoPicker;

  /// После отправки (по умолчанию — переход в чат при [sendViaChat] или на экран заказа).
  final ValueChanged<OrderView>? onSent;

  /// Отправлять бланк через чат (`POST /lists`, вопрос — `POST /chat/messages`).
  final bool sendViaChat;

  /// Строка из пустого поиска (`/blank?add=…`) — дописывается в черновик без дублей.
  final String? initialAdd;

  /// Подпись кнопки отправки (на первом экране — `start.send`).
  final String? submitLabel;

  /// Показывать кнопку «Комментарий» (на первом экране новичка скрыта, чтобы не отвлекать).
  final bool showCommentButton;

  /// Переходить на вкладку чата после отправки (false, если `ListNote` уже на вкладке чата).
  final bool navigateToChatOnSend;

  /// Сохранённые адреса из `ChatState`, если профиль ещё не обновился.
  final List<Address> savedAddresses;
  final String? fallbackName;
  final String? fallbackPhone;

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
  bool _recording = false;

  /// Микрофон включается: второе нажатие «Голосом» не начинает вторую запись
  bool _startingVoice = false;

  /// «Отправить» уже нажали: второе нажатие не начинает отправку заново
  bool _submitting = false;
  int _recordSeconds = 0;

  /// Готовая запись (файл, секунды): ждёт «Отправить» и не теряется, если закрыли шторку или пропала связь.
  (String, int)? _rec;
  Timer? _recordTimer;
  String? _errorKey;
  String? _lastAppliedAdd;

  int _count = 0;
  bool _hasText = false;
  bool _question = false;

  /// На сколько сервер насчитал больше, чем видно по строкам; пока клиент печатает дальше, число не прыгает.
  int _extra = 0;
  Timer? _countTimer;

  /// Переопределённые получатель/адрес для текущего бланка (если пользователь нажал «Изменить»).
  _BlankDelivery? _deliveryOverride;

  @override
  void initState() {
    super.initState();
    // Держим сервис записи, пока открыт экран: без слушателя он удалился бы, пока ждём разрешение на микрофон.
    ref.listenManual(voiceRecorderProvider, (_, _) {});
    final savedDraft = ref.read(listDraftProvider).text;
    var initial = savedDraft;
    final add = widget.initialAdd?.trim() ?? '';
    if (add.isNotEmpty) {
      initial = appendDraftLine(initial, add);
      _lastAppliedAdd = add;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (initial != savedDraft) _persistDraft(initial);
        _textFocus.requestFocus();
      });
    }
    if (initial.isNotEmpty) {
      _text.text = initial;
    }
    if (widget.sticky != null) {
      _text.addListener(_recount);
      _recount();
    }
    _countReady = true;
  }

  String _counted = '';

  void _recount() {
    final text = _text.text;
    if (text == _counted) return; // двигали только курсор
    _counted = text;
    _countTimer?.cancel();
    final question = isQuestionLine(text);
    final unsure = !question && countUnsure(text);
    if (unsure) _countTimer = Timer(const Duration(milliseconds: 500), () => unawaited(_askCount(text)));
    _showCount(question: question, unsure: unsure);
  }

  void _showCount({required bool question, required bool unsure}) {
    final lines = countLines(_text.text);
    // «молоко 2 не надо» — товаров нет, и числа на кнопке тоже
    final count = unsure ? math.max(0, lines + _extra) : lines;
    final hasText = _text.text.trim().isNotEmpty;
    if (count == _count && question == _question && hasText == _hasText) return;
    void apply() {
      _count = count;
      _question = question;
      _hasText = hasText;
    }

    // при открытии экрана build ещё впереди
    _countReady ? setState(apply) : apply();
  }

  bool _countReady = false;

  Future<void> _askCount(String text) async {
    try {
      final n = (await ref.read(listsRepoProvider).countItems(text)).count;
      if (!mounted || _text.text != text) return;
      _extra = n - countLines(text);
      _showCount(question: false, unsure: true);
    } catch (_) {
      // нет связи — остаётся счёт по строкам
    }
  }

  void _shareSticky() {
    final sticky = widget.sticky;
    if (sticky == null) return;
    final has = _hasText || _photos.isNotEmpty || _recording || _rec != null;
    final label = !_question && _count > 0 ? context.t('note.sendCount', {'count': _count}) : context.t('start.send');
    final next = has ? (label: label, busy: _busy, onTap: _submit) : null;
    if (sticky.value == next) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) sticky.value = next;
    });
  }

  @override
  void didUpdateWidget(covariant ListNote oldWidget) {
    super.didUpdateWidget(oldWidget);
    final add = widget.initialAdd?.trim() ?? '';
    if (add.isNotEmpty && add != _lastAppliedAdd) {
      _lastAppliedAdd = add;
      final next = appendDraftLine(_text.text, add);
      final changed = next != _text.text;
      if (changed) _showText(next);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (changed) _persistDraft(next);
        _textFocus.requestFocus();
      });
    }
  }

  void _showText(String value) => _text.value = TextEditingValue(
    text: value,
    selection: TextSelection.collapsed(offset: value.length),
  );

  void _persistDraft(String value) => ref.read(listDraftProvider.notifier).setText(value);

  @override
  void dispose() {
    _recordTimer?.cancel();
    _countTimer?.cancel();
    _dropRec();
    _text.dispose();
    _comment.dispose();
    _textFocus.dispose();
    super.dispose();
  }

  Future<void> _startVoice() async {
    if (_busy || _submitting || _startingVoice || _recording || _rec != null) return;
    setState(() => _startingVoice = true);
    FocusScope.of(context).unfocus();
    unawaited(ref.read(voicePlayerProvider.notifier).stop());
    final status = await ref.read(voiceRecorderProvider).start();
    if (!mounted) return;
    setState(() => _startingVoice = false);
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
      _errorKey = null;
    });
    _recordTimer?.cancel();
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_recording) return;
      final next = _recordSeconds + 1;
      setState(() => _recordSeconds = next);
      if (next >= kMaxVoiceSeconds) {
        showToast(context, context.t('app.account.chat.voiceLimit'));
        unawaited(_stopVoice(toastOnShort: false));
      }
    });
  }

  void _dropRec() {
    final rec = _rec;
    _rec = null;
    if (rec != null) unawaited(File(rec.$1).delete().then((_) {}, onError: (_) {}));
  }

  void _removeRec() {
    unawaited(ref.read(voicePlayerProvider.notifier).stop());
    setState(_dropRec);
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

  Future<(String, int)?> _stopVoice({bool toastOnShort = true}) async {
    if (!_recording) return null;
    _recordTimer?.cancel();
    _recordTimer = null;
    final duration = _recordSeconds;
    setState(() {
      _recording = false;
      _recordSeconds = 0;
    });
    final path = await ref.read(voiceRecorderProvider).stop();
    if (!mounted) return null;
    if (path == null || path.isEmpty || duration < 1) {
      if (path != null && path.isNotEmpty) {
        unawaited(File(path).delete().then((_) {}, onError: (_) {}));
      }
      if (toastOnShort) showToast(context, context.t('app.account.chat.voiceTooShort'));
      return null;
    }
    setState(() => _rec = (path, duration));
    return _rec;
  }

  Future<void> _editDelivery() async {
    final profile = ref.read(sessionProvider);
    final prefs = ref.read(deliveryPrefsProvider);
    final saved = usableAddresses(profile?.addresses);
    final current = _deliveryOverride;
    final initialName = current?.name ?? profile?.name ?? prefs.name ?? '';
    final knownPhone = current?.phone ??
        ((profile?.effectivePhoneFormatted ?? '').isNotEmpty
            ? profile!.effectivePhoneFormatted
            : (prefs.phone != null && prefs.phone!.isNotEmpty ? phoneMask(prefs.phone!) : '+992 '));
    final initialAddrId = current != null ? current.addressId : preferredAddress(saved)?.id;
    final initialDraft = current?.newAddress ??
        (initialAddrId == null
            ? draftForUnsaved(profile?.addresses, prefsAddress: prefs.address, prefsLandmark: prefs.landmark)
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
        kept: FormDraft(ref, 'blank'),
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

  /// Список ушёл: поле пустое, запись удалена.
  void _clearNote() {
    _text.clear();
    _persistDraft('');
    _comment.clear();
    _photos.clear();
    _dropRec();
    _showComment = false;
  }

  /// «Молоко 2 не надо», «отмените»: товаров в тексте нет, это решает сервер. Нет связи — отправляем как список.
  Future<bool> _onlyRefuses(String text) async {
    try {
      return (await ref.read(listsRepoProvider).countItems(text).timeout(const Duration(seconds: 5))).message;
    } catch (_) {
      return false;
    }
  }

  Future<void> _submit() async {
    if (_busy || _submitting || _startingVoice) return;
    _submitting = true;
    try {
      await _send();
    } finally {
      _submitting = false;
    }
  }

  Future<void> _send() async {
    final rec = _recording ? await _stopVoice(toastOnShort: false) : _rec;
    if (!mounted) return;
    if (rec != null) unawaited(ref.read(voicePlayerProvider.notifier).stop());
    final text = _text.text.trim();
    if (text.isEmpty && _photos.isEmpty && rec == null) {
      setState(() => _errorKey = 'note.empty');
      _textFocus.requestFocus();
      return;
    }
    FocusScope.of(context).unfocus();

    // Вопрос или отказ — сообщение оператору, а не заказ. Фото и голосовое — всегда список.
    final onlyText = text.isNotEmpty && _photos.isEmpty && rec == null;
    var isMessage = onlyText && isQuestionLine(text);
    final sendViaChat = widget.sendViaChat && widget.onSent == null;

    // Прежний заказ не доставлен: добавить товары к нему (доставка одна) или оформить новый.
    OpenOrder? addTo;
    var newOrder = false;
    if (sendViaChat && !isMessage) {
      setState(() => _busy = true);
      final (open, refusal) = await (fetchOpenOrder(ref), onlyText ? _onlyRefuses(text) : Future.value(false)).wait;
      if (!mounted) return;
      setState(() => _busy = false);
      isMessage = refusal;
      if (!isMessage) {
        final answer = await askOpenOrder(context, open);
        if (answer == null || !mounted) return;
        addTo = answer.addTo;
        newOrder = answer.newOrder;
      }
    }

    var d = _deliveryOverride;
    final profile = ref.read(sessionProvider);
    final prefs = ref.read(deliveryPrefsProvider);

    // ТЗ от 22.12.2026: если контакты/адрес ещё не заполнены — спрашиваем их шторкой после «Отправить».
    // Закрыли шторку — черновик списка остаётся на месте. К прошлому заказу адрес уже указан.
    if (sendViaChat && d == null && addTo == null) {
      final hasOverrideEnough = isContactKnown(
        profile,
        fallbackName: widget.fallbackName ?? prefs.name,
        fallbackPhone: widget.fallbackPhone ?? prefs.phone,
        fallbackAddresses: widget.savedAddresses,
        needAddress: !isMessage,
      );
      if (!hasOverrideEnough) {
        final res = await showContactSheet(
          context,
          needAddress: !isMessage,
          initialName: widget.fallbackName ?? profile?.name ?? prefs.name,
          initialPhone: widget.fallbackPhone ?? profile?.effectivePhoneFormatted ?? prefs.phone,
          savedAddresses: widget.savedAddresses,
        );
        if (res == null || !mounted) return;
        d = _BlankDelivery(
          name: res.name,
          phone: res.phone,
          addressId: res.addressId,
          newAddress: res.newAddress,
        );
      }
    }

    setState(() {
      _busy = true;
      _errorKey = null;
    });
    final repeatOfId = ref.read(listDraftProvider).repeatOf?.id;
    try {
      final chosenId = d != null ? d.addressId : preferredAddress(usableAddresses(profile?.addresses))?.id;
      final newDraft = d?.newAddress;
      final newAddrText = newDraft != null ? newDraft.resolvedText(context) : (chosenId == null ? prefs.address : null);
      final newLandmark = newDraft != null ? newDraft.landmark : (chosenId == null ? prefs.landmark : null);
      final lat = newDraft != null && newDraft.hasPoint ? newDraft.point!.lat : null;
      final lng = newDraft != null && newDraft.hasPoint ? newDraft.point!.lng : null;

      if (sendViaChat) {
        if (d != null) {
          unawaited(
            ref.read(deliveryPrefsProvider.notifier).save(
              name: d.name,
              phone: d.phone,
              address: chosenId == null ? newAddrText : null,
              landmark: chosenId == null ? newLandmark : null,
            ),
          );
        }

        // 1) Список текстом, фото или голосом → POST /lists, сразу заказ; 2) вопрос со знаком «?» → POST /chat/messages.
        if (addTo != null) {
          await ref.read(listsRepoProvider).sendList(
            text: text,
            comment: _showComment ? _comment.text : null,
            photos: List.of(_photos),
            voicePath: rec?.$1,
            voiceDuration: rec?.$2,
            addToOrderId: addTo.id,
            repeatOfId: repeatOfId,
          );
          if (!mounted) return;
          _clearNote();
        } else if (!isMessage) {
          await ref.read(listsRepoProvider).sendList(
            text: text,
            comment: _showComment ? _comment.text : null,
            photos: List.of(_photos),
            voicePath: rec?.$1,
            voiceDuration: rec?.$2,
            name: d?.name,
            phone: d?.phone,
            addressId: chosenId,
            address: chosenId == null ? newAddrText : null,
            landmark: chosenId == null ? newLandmark : null,
            lat: chosenId == null ? lat : null,
            lng: chosenId == null ? lng : null,
            repeatOfId: repeatOfId,
            newOrder: newOrder,
          );
          if (!mounted) return;
          _clearNote();
        } else if (d != null) {
          final addrInput = chosenId == null ? newDraft?.toInput(context, isDefault: true) : null;
          await ref.read(chatControllerProvider.notifier).start(
            name: d.name,
            phone: d.phone,
            address: addrInput,
          );
        }

        if (isMessage) {
          final comment = _showComment ? _comment.text.trim() : '';
          await ref.read(chatControllerProvider.notifier).send(text: comment.isEmpty ? text : '$text\n$comment');
          if (!mounted) return;
          _clearNote();
        }

        if (!mounted) return;
        ref.read(contactDraftProvider).clear();
        FormDraft(ref, 'blank').forget();
        setState(() {
          _deliveryOverride = null;
          _busy = false;
        });
        ref.invalidate(myOrdersProvider);
        ref.invalidate(chatControllerProvider);
        unawaited(ref.read(profileRepoProvider).me().then((_) {}, onError: (_) {}));
        if (!isMessage) {
          showToast(
            context,
            addTo != null ? context.t('addition.added', {'n': addTo.number}) : context.t('app.account.chat.listSent'),
            tone: ToastTone.success,
          );
        }
        if (widget.navigateToChatOnSend) context.go(AppRoutes.chatTab);
      } else {
        final order = await ref
            .read(listsRepoProvider)
            .sendList(
              text: text,
              comment: _showComment ? _comment.text : null,
              photos: List.of(_photos),
              voicePath: rec?.$1,
              voiceDuration: rec?.$2,
              repeatOfId: repeatOfId,
            );
        if (!mounted) return;
        _clearNote();
        setState(() => _busy = false);
        ref.invalidate(myOrdersProvider);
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
    // «Повторить» с другого экрана кладёт товары в черновик — показываем их в поле.
    ref.listen<String>(listDraftProvider.select((d) => d.text), (_, next) {
      if (next != _text.text) _showText(next);
    });
    final repeatOf = ref.watch(listDraftProvider.select((d) => d.repeatOf));
    _shareSticky();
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
                if (repeatOf != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 6, 20, 4),
                    child: Text(
                      context.t('note.repeatHint', {'n': repeatOf.number}),
                      key: const ValueKey('list-note-repeat'),
                      style: AppText.text(size: 14, weight: FontWeight.w500, color: AppColors.lapis, height: 1.35),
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
                        // строку, которую печатают, не закрывают ни меню, ни закреплённая «Отправить»
                        scrollPadding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.paddingOf(context).bottom + (widget.sticky == null ? 0 : kActionBarHeight)),
                        onChanged: (v) {
                          _persistDraft(v);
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
                          hintStyle: noteStyle.copyWith(color: AppColors.ink3),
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
                if (_recording)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: _NoteRecordingBar(
                      seconds: _recordSeconds,
                      onCancel: _cancelVoice,
                      onStop: () => unawaited(_stopVoice()),
                    ),
                  )
                else if (_rec case final rec?)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Container(
                      key: const ValueKey('list-note-recorded'),
                      padding: const EdgeInsets.fromLTRB(6, 8, 14, 8),
                      decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(AppRadii.button)),
                      child: Row(
                        children: [
                          AppIconButton(
                            icon: LucideIcons.trash2,
                            tooltip: context.t('note.voiceRemove'),
                            variant: AppButtonVariant.danger,
                            onPressed: _busy ? null : _removeRec,
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: VoiceTile(url: '$kLocalAudio${rec.$1}', duration: rec.$2, maxWidth: double.infinity)),
                        ],
                      ),
                    ),
                  ),
                if (widget.showCommentButton && _showComment)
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
                            size: AppButtonSize.md,
                            expand: true,
                            onPressed: _busy || _photosLeft <= 0 ? null : _choosePhotos,
                          );
                          final voice = AppButton(
                            key: const ValueKey('list-note-voice'),
                            label: context.t('note.voice'),
                            icon: LucideIcons.mic,
                            variant: AppButtonVariant.outline,
                            size: AppButtonSize.md,
                            expand: true,
                            loading: _startingVoice,
                            onPressed: _busy || _recording || _rec != null ? null : _startVoice,
                          );
                          final scale = MediaQuery.textScalerOf(context).scale(1);
                          if (box.maxWidth < 300 * scale) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [photo, const SizedBox(height: 8), voice],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(child: photo),
                              const SizedBox(width: 8),
                              Expanded(child: voice),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      KeyedSubtree(
                        key: widget.submitKey,
                        child: AppButton(
                          key: const ValueKey('list-note-submit'),
                          label: widget.submitLabel ?? context.t('note.submit'),
                          icon: LucideIcons.sendHorizontal,
                          size: AppButtonSize.lg,
                          expand: true,
                          loading: _busy,
                          onPressed: _submit,
                        ),
                      ),
                      if (widget.showCommentButton && !_showComment) ...[
                        const SizedBox(height: 6),
                        AppButton(
                          label: context.t('note.addComment'),
                          icon: LucideIcons.messageSquarePlus,
                          variant: AppButtonVariant.ghost,
                          size: AppButtonSize.md,
                          expand: true,
                          onPressed: _busy ? null : () => setState(() => _showComment = true),
                        ),
                      ],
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

/// Поля шторки как набраны, ещё без проверки.
typedef _BlankForm = ({String name, String phone, String? addressId, AddressDraft draft});

class _BlankDeliverySheet extends StatefulWidget {
  const _BlankDeliverySheet({
    required this.saved,
    required this.initialName,
    required this.initialPhone,
    required this.initialAddressId,
    required this.initialDraft,
    required this.kept,
  });

  final List<Address> saved;
  final String initialName;
  final String initialPhone;
  final String? initialAddressId;
  final AddressDraft initialDraft;
  final FormDraft<_BlankForm> kept;

  @override
  State<_BlankDeliverySheet> createState() => _BlankDeliverySheetState();
}

class _BlankDeliverySheetState extends State<_BlankDeliverySheet> {
  late final _BlankForm _start = widget.kept.value ??
      (
        name: widget.initialName,
        phone: widget.initialPhone.isNotEmpty ? widget.initialPhone : '+992 ',
        addressId: widget.initialAddressId,
        draft: widget.initialDraft,
      );
  late final _name = TextEditingController(text: _start.name);
  late final _phone = TextEditingController(text: _start.phone);
  late String? _selectedId = widget.saved.any((a) => a.id == _start.addressId) ? _start.addressId : null;
  late AddressDraft _draft = _start.draft;
  String? _nameErr;
  String? _phoneErr;
  String? _addrErr;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _change(VoidCallback fn) {
    setState(fn);
    widget.kept.keep((name: _name.text, phone: _phone.text, addressId: _selectedId, draft: _draft));
  }

  void _save() {
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    String? ne;
    String? pe;
    String? ae;
    if (name.isNotEmpty && name.length < 2) ne = context.t('blank.errName');
    if (phone.replaceAll(RegExp(r'\D'), '').length > 3 && !phoneValid(phone)) pe = phoneError(context, phone);
    if (_selectedId == null) {
      ae = _draft.validate(context, requireCustomLabel: false);
    }
    setState(() {
      _nameErr = ne;
      _phoneErr = pe;
      _addrErr = ae;
    });
    if (ne != null || pe != null || ae != null) return;
    widget.kept.forget();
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
          onChanged: (_) => _change(() => _nameErr = null),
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
          onChanged: (_) => _change(() => _phoneErr = null),
        ),
        const SizedBox(height: 14),
        AddressChoice(
          saved: widget.saved,
          selectedId: _selectedId,
          onSelect: (id) => _change(() {
            _selectedId = id;
            _addrErr = null;
          }),
          draft: _draft,
          onDraftChanged: (d) => _change(() {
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

/// Куда и кому привезти: две короткие строки (адрес; имя и телефон). Нажатие на блок — изменить.
class _SavedDeliveryBanner extends ConsumerWidget {
  const _SavedDeliveryBanner({this.deliveryOverride, this.onEdit});

  final _BlankDelivery? deliveryOverride;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(sessionProvider);
    final prefs = ref.watch(deliveryPrefsProvider);
    final saved = usableAddresses(profile?.addresses);

    String address = '';
    if (deliveryOverride != null) {
      if (deliveryOverride!.addressId != null) {
        address = saved.where((a) => a.id == deliveryOverride!.addressId).firstOrNull?.chipLabel ?? '';
      } else if (deliveryOverride!.newAddress != null) {
        address = deliveryOverride!.newAddress!.resolvedText(context);
      }
    } else {
      final local = (prefs.address ?? '').trim();
      address = preferredAddress(saved)?.chipLabel ?? (isUsablePlace(text: local, landmark: prefs.landmark) ? local : '');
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
    final who = [if (name.isNotEmpty) name, if (rawPhone.isNotEmpty) rawPhone].join(' · ');
    final onTap = onEdit ?? (profile != null ? () => context.push(AppRoutes.addresses) : null);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Semantics(
        button: onTap != null,
        hint: onTap != null ? context.t('app.account.chat.blankChange') : null,
        child: Material(
          key: const ValueKey('list-note-delivery'),
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.button),
            side: const BorderSide(color: AppColors.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: [
                    const BrandIcon(LucideIcons.mapPin, size: 18, color: AppColors.lapis),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (address.isNotEmpty)
                            Text(
                              address,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tabular(AppText.text(size: 14, weight: FontWeight.w600, height: 1.3)),
                            ),
                          if (who.isNotEmpty)
                            Text(
                              who,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tabular(AppText.text(size: 13, color: AppColors.ink2, height: 1.3)),
                            ),
                        ],
                      ),
                    ),
                    if (onTap != null) ...[
                      const SizedBox(width: 8),
                      const Icon(LucideIcons.pencil, size: 16, color: AppColors.ink3),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NoteRecordingBar extends StatelessWidget {
  const _NoteRecordingBar({required this.seconds, required this.onCancel, required this.onStop});

  final int seconds;
  final VoidCallback onCancel;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('list-note-recording-bar'),
      padding: const EdgeInsets.fromLTRB(6, 6, 8, 6),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(AppRadii.button),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          // Узкий экран или крупный шрифт: остаются время и «Готово».
          final narrow = box.maxWidth < 300 * MediaQuery.textScalerOf(context).scale(1);
          return Row(
            children: [
              AppIconButton(
                icon: LucideIcons.trash2,
                tooltip: context.t('note.voiceRemove'),
                variant: AppButtonVariant.danger,
                onPressed: onCancel,
              ),
              const SizedBox(width: 8),
              Container(
                width: 9,
                height: 9,
                decoration: const BoxDecoration(color: AppColors.pomegranate, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text(formatDuration(seconds), style: tabular(AppText.text(size: 15, weight: FontWeight.w700, color: AppColors.ink))),
              const SizedBox(width: 8),
              if (narrow)
                const Spacer()
              else
                Expanded(
                child: Text(
                  context.t('note.voiceSpeak'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.text(size: 14, color: AppColors.ink2),
                ),
              ),
              const SizedBox(width: 6),
              AppButton(
                label: context.t('note.voiceStop'),
                icon: narrow ? null : LucideIcons.square,
                size: AppButtonSize.sm,
                variant: AppButtonVariant.outline,
                onPressed: onStop,
              ),
            ],
          );
        },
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
