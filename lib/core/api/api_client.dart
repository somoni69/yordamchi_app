import 'dart:async';
import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/customer.dart';
import '../config.dart';
import '../i18n/i18n.dart';
import 'session.dart';

/// Ошибка API. [message] — уже готовый текст для пользователя (сервер отвечает по-русски).
class ApiException implements Exception {
  const ApiException(this.status, this.message, {this.code, this.data});

  /// HTTP-статус; 0 — нет связи.
  final int status;
  final String message;

  /// `code` из тела (напр. OTP_REQUIRED, PRICES_CHANGED).
  final String? code;

  /// Тело ответа об ошибке (Map) или null.
  final Map<String, dynamic>? data;

  bool get isNetwork => status == 0;
  bool get isUnauthorized => status == 401;
  bool get isNotFound => status == 404;
  bool get isConflict => status == 409;
  bool get otpRequired => code == 'OTP_REQUIRED';
  bool get pricesChanged => code == 'PRICES_CHANGED';

  /// `retryAfter` (сек) из 429 OTP.
  int? get retryAfter {
    final v = data?['retryAfter'];
    return v is num ? v.toInt() : null;
  }

  @override
  String toString() => 'ApiException($status${code != null ? ', $code' : ''}): $message';
}

/// Текст ошибки для показа: ApiException.message или общий.
String errorText(Object error) {
  if (error is ApiException) return error.message;
  return 'Ошибка: $error';
}

/// HTTP-клиент: X-Client-Platform, Bearer, 401 → refresh (single-flight) → повтор один раз.
class ApiClient {
  ApiClient(this._store, {Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: Env.apiBase,
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
              sendTimeout: const Duration(seconds: 60),
              // Статусы обрабатываем сами.
              validateStatus: (_) => true,
            ),
          );

  final SessionStore _store;
  final Dio _dio;

  /// Текущий язык (ru|tg) — для `lang` в запросах. Обновляется из localeProvider.
  String lang = 'ru';

  Future<bool>? _refreshing;
  Future<void>? _guestCreating;

  SessionStore get store => _store;

  static String get platform {
    try {
      return Platform.isIOS ? 'ios' : 'android';
    } catch (_) {
      return 'android';
    }
  }

  /// Платформа для /me/devices.
  static String get devicePlatform => platform == 'ios' ? 'IOS' : 'ANDROID';

  // ---------------------------------------------------------------- shortcuts

  Future<dynamic> get(String path, {Map<String, dynamic>? query, bool anonymous = false, bool requireSession = false}) =>
      request('GET', path, query: query, anonymous: anonymous, requireSession: requireSession);

  Future<dynamic> post(String path, {Object? body, Map<String, dynamic>? query, bool anonymous = false, bool requireSession = false}) =>
      request('POST', path, body: body, query: query, anonymous: anonymous, requireSession: requireSession);

  Future<dynamic> put(String path, {Object? body, bool requireSession = false}) =>
      request('PUT', path, body: body, requireSession: requireSession);

  Future<dynamic> patch(String path, {Object? body, Map<String, dynamic>? query, bool requireSession = false}) =>
      request('PATCH', path, body: body, query: query, requireSession: requireSession);

  Future<dynamic> delete(String path, {Object? body, bool requireSession = false}) =>
      request('DELETE', path, body: body, requireSession: requireSession);

  /// Общий запрос. [body] — JSON-объект или [FormData] (multipart).
  /// [anonymous] — без токена (публичный каталог). [requireSession] — создать гостя, если сессии нет.
  /// Возвращает декодированный JSON (Map/List), строку или null (204).
  Future<dynamic> request(
    String method,
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    bool anonymous = false,
    bool requireSession = false,
    CancelToken? cancelToken,
  }) async {
    if (requireSession && !anonymous) await ensureSession();
    return _send(method, path, body: body, query: query, anonymous: anonymous, cancelToken: cancelToken, retried: false);
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    required bool anonymous,
    CancelToken? cancelToken,
    required bool retried,
  }) async {
    final headers = <String, dynamic>{'X-Client-Platform': platform};
    final access = _store.access;
    if (!anonymous && access != null && access.isNotEmpty) headers['Authorization'] = 'Bearer $access';
    final cleanQuery = <String, dynamic>{};
    query?.forEach((k, v) {
      if (v != null && v != '') cleanQuery[k] = v is bool ? v.toString() : v;
    });

    Response<dynamic> res;
    try {
      res = await _dio.request<dynamic>(
        path,
        data: body,
        queryParameters: cleanQuery.isEmpty ? null : cleanQuery,
        cancelToken: cancelToken,
        options: Options(
          method: method,
          headers: headers,
          contentType: body is FormData ? null : (body == null ? null : Headers.jsonContentType),
        ),
      );
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      throw ApiException(0, _noConnectionText);
    }

    final status = res.statusCode ?? 0;
    final data = res.data;

    if (status == 401 && !retried && !anonymous && (_store.refresh?.isNotEmpty ?? false)) {
      final code = data is Map ? data['code'] : null;
      // OTP_REQUIRED — не истёкшая сессия, а требование подтвердить номер.
      if (code != 'OTP_REQUIRED' && await refreshSession()) {
        return _send(
          method,
          path,
          body: body is FormData ? body.clone() : body,
          query: query,
          anonymous: anonymous,
          cancelToken: cancelToken,
          retried: true,
        );
      }
    }

    if (status == 204) return null;
    if (status >= 200 && status < 300) return data;
    throw _toException(status, data, lang);
  }

  String get _noConnectionText => lang == 'tg' ? 'Бо сервер алоқа нест' : 'Нет связи с сервером';

  static ApiException _toException(int status, Object? data, String lang) {
    final map = data is Map ? data.cast<String, dynamic>() : null;
    final tg = lang == 'tg';
    String message = status == 0 ? (tg ? 'Бо сервер алоқа нест' : 'Нет связи с сервером') : (tg ? 'Хатогии $status' : 'Ошибка $status');
    final m = map?['message'];
    if (m is List) {
      message = m.map((e) => e.toString()).join('. ');
    } else if (m is String && m.isNotEmpty) {
      message = m;
    }
    final code = map?['code'];
    return ApiException(status, message, code: code is String ? code : null, data: map);
  }

  // ---------------------------------------------------------------- session

  /// Обновить токены (single-flight). false — не удалось; при 401 сессия очищается.
  Future<bool> refreshSession() {
    final token = _store.refresh;
    if (token == null || token.isEmpty) return Future.value(false);
    return _refreshing ??= _doRefresh(token).whenComplete(() => _refreshing = null);
  }

  Future<bool> _doRefresh(String token) async {
    try {
      final res = await _dio.post<dynamic>(
        '/auth/refresh',
        data: {'refreshToken': token},
        options: Options(headers: {'X-Client-Platform': platform}, contentType: Headers.jsonContentType),
      );
      final status = res.statusCode ?? 0;
      if (status < 200 || status >= 300) {
        if (status == 401) await _store.clear();
        return false;
      }
      await saveTokens(TokenPair.fromJson((res.data as Map).cast<String, dynamic>()));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Гарантировать сессию: создать гостя (POST /auth/guest), если токенов нет. Single-flight.
  Future<void> ensureSession() {
    if (_store.hasSession) return Future.value();
    return _guestCreating ??= _createGuest().whenComplete(() => _guestCreating = null);
  }

  Future<void> _createGuest() async {
    final data = await _send('POST', '/auth/guest', body: {'lang': lang}, anonymous: true, retried: true);
    if (data is! Map) throw ApiException(500, lang == 'tg' ? 'Оғози сессия муяссар нашуд' : 'Не удалось начать сессию');
    await saveTokens(TokenPair.fromJson(data.cast<String, dynamic>()));
  }

  Future<void> saveTokens(TokenPair pair) =>
      _store.save(accessToken: pair.accessToken, refreshToken: pair.refreshToken, profile: pair.customer);
}

/// Единственный ApiClient. `lang` синхронизируется с localeProvider.
final apiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient(ref.watch(sessionStoreProvider));
  client.lang = ref.read(localeProvider).code;
  ref.listen<AppLang>(localeProvider, (_, next) => client.lang = next.code);
  return client;
});
