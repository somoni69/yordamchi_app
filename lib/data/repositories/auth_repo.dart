import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../models/customer.dart';

/// Вход по SMS, гость, выход, удаление аккаунта.
class AuthRepo {
  AuthRepo(this._api);

  final ApiClient _api;

  /// Создать гостевую сессию, если её нет (single-flight).
  Future<void> ensureSession() => _api.ensureSession();

  /// POST /auth/otp/request. 429 → ApiException с `retryAfter`.
  Future<OtpRequestResult> requestOtp(String phone) async {
    final data = await _api.post('/auth/otp/request', body: {'phone': phone, 'lang': _api.lang}, anonymous: true);
    return OtpRequestResult.fromJson(data as Map<String, dynamic>);
  }

  /// POST /auth/otp/verify с текущим гостевым Bearer (объединяет гостевой профиль).
  /// Сохраняет сессию → sessionProvider обновится, сокет переподключится.
  Future<CustomerProfile> verifyOtp(String phone, String code, {String? name}) async {
    final trimmed = name?.trim();
    final data = await _api.post(
      '/auth/otp/verify',
      body: {'phone': phone, 'code': code, 'lang': _api.lang, if (trimmed != null && trimmed.isNotEmpty) 'name': trimmed},
    );
    final pair = TokenPair.fromJson(data as Map<String, dynamic>);
    await _api.saveTokens(pair);
    return pair.customer;
  }

  /// Выход: DELETE /me/devices/{token} (если есть push-токен), POST /auth/logout, очистка сессии.
  /// Ошибки сети игнорируются — локальная сессия очищается всегда.
  Future<void> logout({String? pushToken}) async {
    final refresh = _api.store.refresh;
    if (pushToken != null && pushToken.isNotEmpty && _api.store.hasSession) {
      try {
        await _api.delete('/me/devices/${Uri.encodeComponent(pushToken)}');
      } catch (_) {}
    }
    if (refresh != null && refresh.isNotEmpty) {
      try {
        await _api.post('/auth/logout', body: {'refreshToken': refresh});
      } catch (_) {}
    }
    await _api.store.clear();
  }

  /// DELETE /me (только подтверждённый номер), затем очистка сессии.
  Future<void> deleteAccount() async {
    await _api.delete('/me');
    await _api.store.clear();
  }
}

final authRepoProvider = Provider<AuthRepo>((ref) => AuthRepo(ref.watch(apiClientProvider)));
