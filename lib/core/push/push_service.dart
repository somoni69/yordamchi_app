import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/profile_repo.dart';
import '../api/api_client.dart';
import '../api/session.dart';

/// Фоновый обработчик FCM (вызывается Android/iOS в отдельном изоляте, когда приложение свёрнуто/выгружено).
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
  } catch (_) {}
}

/// Входящее push-сообщение на переднем плане.
class PushMessage {
  const PushMessage({this.title, this.body, this.data = const {}});

  final String? title;
  final String? body;
  final Map<String, dynamic> data;

  String? get orderId {
    final v = data['orderId'];
    return v is String && v.isNotEmpty ? v : null;
  }

  String? get requestId {
    final v = data['requestId'];
    return v is String && v.isNotEmpty ? v : null;
  }

  /// selection | status | autoreply | text | promo
  String? get kind => data['kind'] as String?;
}

/// Куда вести по тапу на push:
/// - `requestId` → `/requests/:id`
/// - `orderId` → `/orders/:id`
/// - `url` с `/s/:token` → `/s/:token`
/// - иначе `/chat`.
String pushRoute(Map<String, dynamic> data) {
  final reqId = data['requestId'];
  if (reqId is String && reqId.isNotEmpty) return '/requests/${Uri.encodeComponent(reqId)}';
  final orderId = data['orderId'];
  if (orderId is String && orderId.isNotEmpty) return '/orders/${Uri.encodeComponent(orderId)}';
  final rawUrl = data['url'];
  if (rawUrl is String && rawUrl.isNotEmpty) {
    final m = RegExp(r'/s/([^/?#]+)').firstMatch(rawUrl);
    if (m != null) return '/s/${m.group(1)}';
  }
  return '/chat';
}

/// FCM. Бэкенд шлёт по классическому registration token (FCM HTTP v1 `message.token`),
/// поэтому используем getToken/onTokenRefresh, а не новый FID (register/onRegistered).
/// Если Firebase не настроен (нет google-services.json / GoogleService-Info.plist) — всё no-op.
class PushService {
  PushService(this._ref);

  final Ref _ref;
  bool _available = false;
  String? _token;
  String? _registeredFor;
  void Function(String location)? _navigate;
  String? _pendingRoute;
  final _foreground = StreamController<PushMessage>.broadcast();
  final List<StreamSubscription<dynamic>> _subs = [];

  /// Firebase инициализирован и пуши доступны.
  bool get available => _available;

  /// FCM-токен устройства (null, если недоступен).
  String? get token => _token;

  /// Сообщения, пришедшие при открытом приложении (показать тостом и т.п.).
  Stream<PushMessage> get foregroundMessages => _foreground.stream;

  /// Инициализация в main(). Никогда не бросает.
  Future<void> init() async {
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      _available = true;
    } catch (e) {
      debugPrint('Push disabled: Firebase not configured ($e)');
      _available = false;
      return;
    }
    try {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      final fm = FirebaseMessaging.instance;
      await fm.setForegroundNotificationPresentationOptions(alert: true, badge: true, sound: true);
      _subs.add(
        FirebaseMessaging.onMessage.listen((m) {
          _foreground.add(PushMessage(title: m.notification?.title, body: m.notification?.body, data: m.data));
        }),
      );
      _subs.add(FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(m.data)));
      // onTokenRefresh/getToken помечены устаревшими в firebase_messaging 17, но замена
      // (onRegistered) отдаёт FID, а бэкенд шлёт FCM v1 `message.token` — нужен именно токен.
      _subs.add(
        // ignore: deprecated_member_use
        fm.onTokenRefresh.listen((t) {
          _token = t;
          _registeredFor = null;
          unawaited(registerDevice());
        }),
      );
      final initial = await fm.getInitialMessage();
      if (initial != null) _open(initial.data);
      // Разрешение уже выдано ранее — берём токен сразу; если ещё не спрашивали и сессия есть — запросим.
      final current = await fm.getNotificationSettings();
      if (current.authorizationStatus == AuthorizationStatus.authorized || current.authorizationStatus == AuthorizationStatus.provisional) {
        // ignore: deprecated_member_use
        _token = await fm.getToken();
        unawaited(registerDevice());
      }
    } catch (e) {
      debugPrint('Push init error: $e');
    }
  }

  /// Запросить разрешение и получить токен; затем зарегистрировать устройство, если есть сессия.
  Future<bool> requestPermission() async {
    if (!_available) return false;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(alert: true, badge: true, sound: true);
      final granted =
          settings.authorizationStatus == AuthorizationStatus.authorized || settings.authorizationStatus == AuthorizationStatus.provisional;
      if (!granted) return false;
      // ignore: deprecated_member_use
      _token = await FirebaseMessaging.instance.getToken();
      await registerDevice();
      return _token != null;
    } catch (e) {
      debugPrint('Push permission error: $e');
      return false;
    }
  }

  /// Уведомления запрещены в настройках телефона: сам телефон больше не спросит, включить можно только там.
  Future<bool> isDenied() async {
    if (!_available) return false;
    try {
      return (await FirebaseMessaging.instance.getNotificationSettings()).authorizationStatus == AuthorizationStatus.denied;
    } catch (_) {
      return false;
    }
  }

  /// POST /me/devices для текущего покупателя (один раз на покупателя/токен).
  Future<void> registerDevice() async {
    final token = _token;
    final api = _ref.read(apiClientProvider);
    final customerId = _ref.read(sessionProvider)?.id;
    if (!_available || token == null || !api.store.hasSession || customerId == null) return;
    final key = '$customerId:$token';
    if (_registeredFor == key) return;
    try {
      await _ref.read(profileRepoProvider).registerDevice(token);
      _registeredFor = key;
    } catch (e) {
      debugPrint('Push register error: $e');
    }
  }

  /// Подключить навигацию (из роутера). Отложенный переход по push выполняется сразу.
  void attachRouter(void Function(String location) navigate) {
    _navigate = navigate;
    final pending = _pendingRoute;
    if (pending != null) {
      _pendingRoute = null;
      navigate(pending);
    }
  }

  void _open(Map<String, dynamic> data) {
    final route = pushRoute(data);
    final nav = _navigate;
    if (nav != null) {
      nav(route);
    } else {
      _pendingRoute = route;
    }
  }

  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _foreground.close();
  }
}

/// Сервис push. Разрешение запрашивается только из настроек или после явного действия
/// пользователя: системный диалог на первом запуске Apple часто отклоняет.
/// Держится живым из App.
final pushServiceProvider = Provider<PushService>((ref) {
  final service = PushService(ref);
  ref.listen<String?>(sessionProvider.select((p) => p?.id), (prev, next) {
    if (next != null && prev != next) unawaited(service.registerDevice());
  });
  ref.onDispose(service.dispose);
  return service;
});
