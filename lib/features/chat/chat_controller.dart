import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/realtime/realtime.dart';
import '../../data/models/chat.dart';
import '../../data/models/customer.dart';
import '../../data/repositories/chat_repo.dart';
import '../../data/repositories/profile_repo.dart';
import '../orders/addition_sheet.dart';

/// Находится ли пользователь прямо сейчас на экране чата (корневая вкладка или `/chat`).
class ChatActiveNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setActive(bool value) => state = value;
}

final chatActiveProvider = NotifierProvider<ChatActiveNotifier, bool>(ChatActiveNotifier.new);

/// Заказы, которые клиент подтвердил в этом запуске: «Заказ подтверждён» он уже видит, тост и счётчик о том же не нужны.
final confirmedHereProvider = Provider<Set<String>>((ref) => {});

/// Счётчик непрочитанных сообщений оператора для бейджа на вкладке «Чат».
class ChatUnreadNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void increment() => state = state + 1;

  void reset() {
    if (state != 0) state = 0;
  }
}

final chatUnreadCountProvider = NotifierProvider<ChatUnreadNotifier, int>(ChatUnreadNotifier.new);

/// Объединить сообщения по id и отсортировать по createdAt (как web mergeMessages).
List<ChatMessage> mergeChatMessages(List<ChatMessage> a, List<ChatMessage> b) {
  final map = <String, ChatMessage>{for (final m in a) m.id: m};
  for (final m in b) {
    map[m.id] = m;
  }
  final list = map.values.toList();
  final far = DateTime.utc(9999);
  // Стабильная сортировка: при совпадении createdAt клиентское сообщение раньше автоответа, затем по id.
  final indexed = list.asMap().entries.toList()
    ..sort((x, y) {
      final c = (x.value.createdAt ?? far).compareTo(y.value.createdAt ?? far);
      if (c != 0) return c;
      if (x.value.isMine != y.value.isMine) return x.value.isMine ? -1 : 1;
      final idCmp = x.value.id.compareTo(y.value.id);
      return idCmp != 0 ? idCmp : x.key.compareTo(y.key);
    });
  return [for (final e in indexed) e.value];
}

/// Состояние чата: GET /chat, start, send (текст/фото/голосовое), ответ «добавить или новый»; живые сообщения из сокета (`chat:message`).
class ChatController extends AsyncNotifier<ChatState> {
  @override
  Future<ChatState> build() async {
    ref.listen<AsyncValue<ChatMessage>>(chatMessageStreamProvider, (_, next) {
      final m = next.value;
      // Уведомления по заявкам на услуги не добавляются в ленту чата (docs/api.md).
      // Исключение — карточка «Адрес найден» (meta.kind == 'address').
      if (m != null && (m.meta?.isRequest != true || m.meta?.isAddress == true)) _merge([m]);
    });
    return ref.read(chatRepoProvider).get();
  }

  void _merge(List<ChatMessage> add) {
    final s = state.value;
    if (s == null || add.isEmpty) return;
    state = AsyncData(s.copyWith(messages: mergeChatMessages(s.messages, add)));
  }

  /// POST /chat/start (имя, телефон без SMS, адрес с меткой/ориентиром/точкой).
  Future<void> start({String? name, String? phone, AddressInput? address}) async {
    final prev = state.value;
    final s = await ref.read(chatRepoProvider).start(name: name, phone: phone, address: address);
    if (!ref.mounted) return;
    state = AsyncData(
      ChatState(
        started: true,
        needsOnboarding: s.needsOnboarding,
        conversationId: s.conversationId ?? prev?.conversationId,
        name: name ?? s.name ?? prev?.name,
        phone: phone ?? s.phone ?? prev?.phone,
        addresses: s.addresses.isNotEmpty ? s.addresses : (prev?.addresses ?? const []),
        lastOrder: s.lastOrder ?? prev?.lastOrder,
        messages: mergeChatMessages(prev?.messages ?? const [], s.messages),
        addressHelp: s.addressHelp ?? prev?.addressHelp,
        work: s.work ?? prev?.work,
      ),
    );
    // Обновляем локальный профиль в фоне, чтобы имя, contactPhone и адрес сразу попали в другие вкладки.
    unawaited(ref.read(profileRepoProvider).me().then((_) {}, onError: (_) {}));
  }

  /// POST /chat/messages (текст, фото и/или голосовое). Ответные сообщения вливаются в ленту.
  Future<ChatSendResult> send({
    String? text,
    bool asList = false,
    List<String> photos = const [],
    String? voicePath,
    int? voiceDuration,
  }) async {
    final r = await ref.read(chatRepoProvider).send(
      text: text,
      asList: asList,
      photos: photos,
      voicePath: voicePath,
      voiceDuration: voiceDuration,
    );
    if (ref.mounted) _merge(r.messages);
    return r;
  }

  /// «Добавить к заказу №…» или «Новый заказ» под сообщением с товарами.
  Future<void> answerAddition(String messageId, AdditionChoice choice) async {
    try {
      final messages = await ref.read(chatRepoProvider).answerAddition(messageId, choice.api);
      if (ref.mounted) _merge(messages);
    } catch (_) {
      // заказ успели подобрать — после обновления останется только «Новый заказ»
      if (ref.mounted) ref.invalidateSelf();
      rethrow;
    }
  }
}

final chatControllerProvider = AsyncNotifierProvider.autoDispose<ChatController, ChatState>(ChatController.new);
