import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../data/models/chat.dart';
import '../../data/models/json.dart';
import '../../data/models/order.dart';
import '../../data/models/service_request.dart';
import '../api/api_client.dart';
import '../api/session.dart';
import '../config.dart';

/// Реалтайм покупателя: Socket.IO namespace `/client`.
/// События: `order:changed` (перезапросить заказ), `chat:message` (добавить в чат), `auth_error` (refresh + reconnect через 3 с).
class RealtimeService {
  RealtimeService(this._api);

  final ApiClient _api;
  io.Socket? _socket;
  Timer? _retry;
  bool _disposed = false;

  final _orderChanged = StreamController<OrderChangedEvent>.broadcast();
  final _requestChanged = StreamController<RequestChangedEvent>.broadcast();
  final _chatMessage = StreamController<ChatMessage>.broadcast();
  final _connected = ValueNotifier<bool>(false);

  Stream<OrderChangedEvent> get orderChanged => _orderChanged.stream;
  Stream<RequestChangedEvent> get requestChanged => _requestChanged.stream;
  Stream<ChatMessage> get chatMessage => _chatMessage.stream;

  /// Подключён ли сокет.
  ValueListenable<bool> get connected => _connected;

  /// Подключиться (если есть access-токен). Повторный вызов — no-op, если уже подключены.
  void connect() {
    if (_disposed) return;
    final access = _api.store.access;
    if (access == null || access.isEmpty) return;
    if (_socket != null) {
      if (_socket!.disconnected) _socket!.connect();
      return;
    }
    final socket = io.io(
      Env.socketUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableForceNew()
          .enableReconnection()
          .setAuthFn((cb) => cb({'token': _api.store.access}))
          .build(),
    );
    socket.onConnect((_) => _connected.value = true);
    socket.onDisconnect((reason) {
      _connected.value = false;
      // после обрыва сокет подключается сам, а когда соединение закрыл сервер (перезапуск, отказ) — нет
      if (reason == 'io server disconnect') _retry ??= Timer(AppConst.socketReconnectDelay, _reopen);
    });
    // сеть не пускает WebSocket — обычные запросы вместо него
    socket.onConnectError((_) => socket.io.options?['transports'] = ['polling', 'websocket']);
    socket.on('order:changed', (data) {
      final m = asMapOrNull(data);
      if (m != null) _orderChanged.add(OrderChangedEvent.fromJson(m));
    });
    socket.on('request:changed', (data) {
      final m = asMapOrNull(data);
      if (m != null) _requestChanged.add(RequestChangedEvent.fromJson(m));
    });
    socket.on('chat:message', (data) {
      final m = asMapOrNull(data);
      if (m != null) _chatMessage.add(ChatMessage.fromJson(m));
    });
    socket.on('auth_error', (_) => _onAuthError());
    _socket = socket;
    socket.connect();
  }

  void _onAuthError() {
    // Токен истёк — обновим сессию и переподключимся с новым через 3 с.
    _retry?.cancel();
    _retry = Timer(AppConst.socketReconnectDelay, () async {
      _retry = null;
      if (_disposed) return;
      final ok = await _api.refreshSession();
      if (_disposed) return;
      _socket?.disconnect();
      if (ok) _socket?.connect();
    });
  }

  void _reopen() {
    _retry = null;
    if (!_disposed && (_socket?.disconnected ?? false)) _socket!.connect();
  }

  /// Сбросить сокет (после входа/выхода) и подключиться заново, если есть сессия.
  void reconnect() {
    disconnect();
    connect();
  }

  void disconnect() {
    _retry?.cancel();
    _retry = null;
    _socket?.dispose();
    _socket = null;
    _connected.value = false;
  }

  void dispose() {
    _disposed = true;
    disconnect();
    _orderChanged.close();
    _requestChanged.close();
    _chatMessage.close();
    _connected.dispose();
  }
}

/// Сервис реалтайма. Переподключается при смене покупателя (вход/выход/создание гостя).
/// Держится живым из App (ref.watch в корне).
final realtimeProvider = Provider<RealtimeService>((ref) {
  final service = RealtimeService(ref.watch(apiClientProvider));
  ref.listen<String?>(sessionProvider.select((p) => p?.id), (prev, next) {
    if (prev == next) return;
    if (next == null) {
      service.disconnect();
    } else {
      service.reconnect();
    }
  });
  service.connect();
  ref.onDispose(service.dispose);
  return service;
});

/// Счётчик восстановлений связи: что изменилось, пока сокета не было, событием уже не придёт — экраны обновляются по нему.
class ReconnectNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final reconnectProvider = NotifierProvider<ReconnectNotifier, int>(ReconnectNotifier.new);

/// Поток `order:changed`.
final orderChangedStreamProvider = StreamProvider<OrderChangedEvent>((ref) => ref.watch(realtimeProvider).orderChanged);

/// Поток `request:changed`.
final requestChangedStreamProvider = StreamProvider<RequestChangedEvent>((ref) => ref.watch(realtimeProvider).requestChanged);

/// Поток `chat:message`.
final chatMessageStreamProvider = StreamProvider<ChatMessage>((ref) => ref.watch(realtimeProvider).chatMessage);
