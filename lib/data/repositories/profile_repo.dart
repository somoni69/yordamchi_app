import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../models/customer.dart';
import '../models/json.dart';

/// Профиль, адреса, устройства. Каждый ответ с профилем сохраняется в сессию (sessionProvider обновится).
class ProfileRepo {
  ProfileRepo(this._api);

  final ApiClient _api;

  Future<CustomerProfile> _save(Object? data) async {
    final p = CustomerProfile.fromJson(asMap(data));
    await _api.store.setProfile(p);
    return p;
  }

  /// GET /me (null, если сессии нет).
  Future<CustomerProfile?> me() async {
    if (!_api.store.hasSession) return null;
    return _save(await _api.get('/me'));
  }

  /// PATCH /me (`phone` меняет контактный номер для заказов без SMS).
  Future<CustomerProfile> update({
    String? name,
    String? phone,
    String? lang,
    bool? notifyStatus,
    bool? notifyPromos,
  }) async {
    return _save(
      await _api.patch(
        '/me',
        requireSession: true,
        body: {
          if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
          if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
          'lang': ?lang,
          'notifyStatus': ?notifyStatus,
          'notifyPromos': ?notifyPromos,
        },
      ),
    );
  }

  /// POST /me/addresses (не более 10). Нужен текст (от 3 символов) или точка на карте.
  Future<CustomerProfile> addAddress(
    String? text, {
    String? label,
    String? landmark,
    double? lat,
    double? lng,
    bool? isDefault,
  }) async {
    final input = AddressInput(label: label, text: text, landmark: landmark, lat: lat, lng: lng, isDefault: isDefault);
    return _save(await _api.post('/me/addresses', requireSession: true, body: input.toJson()));
  }

  /// PATCH /me/addresses/{id}. Переданные поля обновляются (передайте `includeNulls: true`, чтобы очистить метку/ориентир/точку).
  Future<CustomerProfile> updateAddress(
    String id,
    String? text, {
    String? label,
    String? landmark,
    double? lat,
    double? lng,
    bool? isDefault,
    bool includeNulls = false,
  }) async {
    final input = AddressInput(label: label, text: text, landmark: landmark, lat: lat, lng: lng, isDefault: isDefault);
    return _save(
      await _api.patch(
        '/me/addresses/${Uri.encodeComponent(id)}',
        requireSession: true,
        body: input.toJson(includeNulls: includeNulls),
      ),
    );
  }

  /// DELETE /me/addresses/{id}.
  Future<CustomerProfile> deleteAddress(String id) async => _save(await _api.delete('/me/addresses/${Uri.encodeComponent(id)}'));

  /// POST /me/devices {token, platform: IOS|ANDROID}.
  Future<void> registerDevice(String token, {String? platform}) async {
    await _api.post('/me/devices', body: {'token': token, 'platform': platform ?? ApiClient.devicePlatform});
  }

  /// DELETE /me/devices/{token}.
  Future<void> deleteDevice(String token) async {
    await _api.delete('/me/devices/${Uri.encodeComponent(token)}');
  }
}

final profileRepoProvider = Provider<ProfileRepo>((ref) => ProfileRepo(ref.watch(apiClientProvider)));
