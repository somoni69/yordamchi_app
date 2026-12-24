import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/api/session.dart';
import '../models/chat.dart';
import '../models/customer.dart';
import '../models/json.dart';
import 'multipart.dart';

/// Чат с оператором (Bearer, гость допустим — сессия создаётся лениво).
class ChatRepo {
  ChatRepo(this._api);

  final ApiClient _api;

  /// GET /chat.
  Future<ChatState> get() async => ChatState.fromJson(asMap(await _api.get('/chat', requireSession: true)));

  /// POST /chat/start `{name?, phone?, address?: {label?, text?, landmark?, lat?, lng?}}`.
  Future<ChatState> start({String? name, String? phone, AddressInput? address}) async {
    final data = asMap(
      await _api.post(
        '/chat/start',
        requireSession: true,
        body: {
          if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
          if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
          if (address != null) 'address': address.toJson(),
        },
      ),
    );
    return ChatState.fromJson({...data, 'started': true});
  }

  /// POST /chat/messages (multipart): text?, asList?, photos[], voice? (+ voiceDuration?).
  Future<ChatSendResult> send({
    String? text,
    bool asList = false,
    List<String> photos = const [],
    String? voicePath,
    int? voiceDuration,
  }) async {
    final form = FormData();
    if (text != null && text.trim().isNotEmpty) form.fields.add(MapEntry('text', text.trim()));
    if (asList && voicePath == null) form.fields.add(const MapEntry('asList', 'true'));
    if (voicePath != null && voicePath.isNotEmpty) {
      form.files.add(MapEntry('voice', await audioPart(voicePath)));
      if (voiceDuration != null && voiceDuration >= 0) {
        form.fields.add(MapEntry('voiceDuration', voiceDuration.toString()));
      }
    }
    await addPhotos(form, photos);
    return ChatSendResult.fromJson(asMap(await _api.post('/chat/messages', body: form, requireSession: true)));
  }

  /// POST /chat/kind — список это или вопрос: то же правило, по которому сервер создаст заказ.
  Future<bool> isList(String text) async => asBool(asMap(await _api.post('/chat/kind', body: {'text': text}, requireSession: true))['list']);

  /// POST /chat/messages/{id}/addition — ответ на вопрос под сообщением: `add` (к прежнему заказу), `new` или `cancel`.
  /// 409 — курьер успел забрать заказ, остался только новый.
  Future<List<ChatMessage>> answerAddition(String messageId, String action) async => asList(
    asMap(
      await _api.post('/chat/messages/${Uri.encodeComponent(messageId)}/addition', body: {'action': action}, requireSession: true),
    )['messages'],
    ChatMessage.fromJson,
  );

  /// GET /chat/notify — ссылка на Telegram-бота для уведомлений (null на старом API или без сессии).
  Future<NotifyState?> notifyState() async {
    try {
      return NotifyState.fromJson(asMap(await _api.get('/chat/notify', requireSession: false)));
    } on ApiException catch (e) {
      if (e.isNotFound || e.status == 401 || e.status == 403) return null;
      rethrow;
    }
  }
}

final chatRepoProvider = Provider<ChatRepo>((ref) => ChatRepo(ref.watch(apiClientProvider)));

/// Состояние Telegram-уведомлений (`GET /chat/notify`), не шумит при ошибке и не ходит без сессии.
final notifyStateProvider = FutureProvider.autoDispose<NotifyState?>((ref) async {
  ref.watch(sessionProvider);
  if (!ref.watch(sessionStoreProvider).hasSession) return null;
  try {
    return await ref.watch(chatRepoProvider).notifyState();
  } catch (_) {
    return null;
  }
}, retry: (_, _) => null);
