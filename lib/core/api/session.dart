import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/models/customer.dart';

/// Хранилище сессии: токены в secure storage, профиль — JSON-кэш в SharedPreferences.
/// Значения держатся в памяти, запись на диск асинхронная.
class SessionStore {
  SessionStore(this._prefs, [FlutterSecureStorage? secure]) : _secure = secure ?? const FlutterSecureStorage();

  static const _kAccess = 'ydm.c.access';
  static const _kRefresh = 'ydm.c.refresh';
  static const _kProfile = 'ydm.c.profile';

  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure;
  final _controller = StreamController<CustomerProfile?>.broadcast();

  String? _access;
  String? _refresh;
  CustomerProfile? _profile;

  String? get access => _access;
  String? get refresh => _refresh;
  CustomerProfile? get profile => _profile;

  /// Есть ли токены (гостевые или подтверждённые).
  bool get hasSession => (_access?.isNotEmpty ?? false) || (_refresh?.isNotEmpty ?? false);

  /// Изменения профиля (null — сессия очищена).
  Stream<CustomerProfile?> get changes => _controller.stream;

  /// Загрузить из хранилищ (вызывается в main()).
  Future<void> load() async {
    try {
      _access = await _secure.read(key: _kAccess);
      _refresh = await _secure.read(key: _kRefresh);
    } catch (_) {
      // Повреждённое хранилище (напр. после переустановки на Android) — начинаем заново.
      _access = null;
      _refresh = null;
      try {
        await _secure.deleteAll();
      } catch (_) {}
    }
    final raw = _prefs.getString(_kProfile);
    if (raw != null && hasSession) {
      try {
        _profile = CustomerProfile.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
      } catch (_) {
        _profile = null;
      }
    }
  }

  /// Сохранить токены (+ профиль).
  Future<void> save({required String accessToken, required String refreshToken, CustomerProfile? profile}) async {
    _access = accessToken;
    _refresh = refreshToken;
    if (profile != null) _profile = profile;
    _controller.add(_profile);
    await Future.wait([
      _secure.write(key: _kAccess, value: accessToken).catchError((_) {}),
      _secure.write(key: _kRefresh, value: refreshToken).catchError((_) {}),
      if (profile != null) _prefs.setString(_kProfile, jsonEncode(profile.toJson())),
    ]);
  }

  Future<void> setProfile(CustomerProfile? profile) async {
    _profile = profile;
    _controller.add(profile);
    if (profile == null) {
      await _prefs.remove(_kProfile);
    } else {
      await _prefs.setString(_kProfile, jsonEncode(profile.toJson()));
    }
  }

  Future<void> clear() async {
    _access = null;
    _refresh = null;
    _profile = null;
    _controller.add(null);
    await Future.wait([
      _secure.delete(key: _kAccess).catchError((_) {}),
      _secure.delete(key: _kRefresh).catchError((_) {}),
      _prefs.remove(_kProfile),
    ]);
  }
}

/// SessionStore, загружается в main() и подменяется через overrides.
final sessionStoreProvider = Provider<SessionStore>((ref) => throw UnimplementedError('sessionStoreProvider must be overridden in main()'));

/// Текущий профиль покупателя (null — сессии ещё нет). Обновляется при любой записи в SessionStore.
final sessionProvider = NotifierProvider<SessionNotifier, CustomerProfile?>(SessionNotifier.new);

class SessionNotifier extends Notifier<CustomerProfile?> {
  @override
  CustomerProfile? build() {
    final store = ref.watch(sessionStoreProvider);
    final sub = store.changes.listen((p) => state = p);
    ref.onDispose(sub.cancel);
    return store.profile;
  }

  SessionStore get _store => ref.read(sessionStoreProvider);

  bool get hasSession => _store.hasSession;
  bool get isVerified => state != null && !state!.isGuest;

  /// Локально заменить профиль (после PATCH /me и т.п.).
  Future<void> setProfile(CustomerProfile profile) => _store.setProfile(profile);
}

/// Подтверждён ли номер (не гость).
final isLoggedInProvider = Provider<bool>((ref) {
  final p = ref.watch(sessionProvider);
  return p != null && !p.isGuest;
});
