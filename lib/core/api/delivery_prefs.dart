import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../storage.dart';

/// Локально сохранённые реквизиты доставки (вводятся один раз при старте чата
/// или при оформлении заказа и автоматически подставляются в последующие заказы).
///
/// Серверная модель `Address` хранит только текст адреса (без отдельного поля `landmark`),
/// поэтому ориентир и фолбэк-адрес/телефон кешируются локально в `SharedPreferences`.
class DeliveryPrefsData {
  const DeliveryPrefsData({this.name, this.phone, this.address, this.landmark});

  final String? name;
  final String? phone;
  final String? address;
  final String? landmark;

  bool get hasAddress => (address ?? '').trim().length >= 5;
  bool get hasPhone => (phone ?? '').trim().isNotEmpty;

  DeliveryPrefsData copyWith({String? name, String? phone, String? address, String? landmark}) => DeliveryPrefsData(
    name: name ?? this.name,
    phone: phone ?? this.phone,
    address: address ?? this.address,
    landmark: landmark ?? this.landmark,
  );
}

class DeliveryPrefsNotifier extends Notifier<DeliveryPrefsData> {
  static const _kName = 'ydm.delivery.name';
  static const _kPhone = 'ydm.delivery.phone';
  static const _kAddress = 'ydm.delivery.address';
  static const _kLandmark = 'ydm.delivery.landmark';

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  DeliveryPrefsData build() {
    final p = ref.watch(sharedPreferencesProvider);
    return DeliveryPrefsData(
      name: _nonEmpty(p.getString(_kName)),
      phone: _nonEmpty(p.getString(_kPhone)),
      address: _nonEmpty(p.getString(_kAddress)),
      landmark: _nonEmpty(p.getString(_kLandmark)),
    );
  }

  static String? _nonEmpty(String? v) {
    final t = v?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  /// Сохранить переданные (непустые) поля; `null` оставляет предыдущее значение.
  Future<void> save({String? name, String? phone, String? address, String? landmark}) async {
    final next = DeliveryPrefsData(
      name: name != null ? _nonEmpty(name) : state.name,
      phone: phone != null ? _nonEmpty(phone) : state.phone,
      address: address != null ? _nonEmpty(address) : state.address,
      landmark: landmark != null ? _nonEmpty(landmark) : state.landmark,
    );
    state = next;
    await Future.wait([
      if (name != null) _write(_kName, next.name),
      if (phone != null) _write(_kPhone, next.phone),
      if (address != null) _write(_kAddress, next.address),
      if (landmark != null) _write(_kLandmark, next.landmark),
    ]);
  }

  Future<void> clear() async {
    state = const DeliveryPrefsData();
    await Future.wait([
      _prefs.remove(_kName),
      _prefs.remove(_kPhone),
      _prefs.remove(_kAddress),
      _prefs.remove(_kLandmark),
    ]);
  }

  Future<void> _write(String key, String? value) => value == null ? _prefs.remove(key) : _prefs.setString(key, value);
}

final deliveryPrefsProvider = NotifierProvider<DeliveryPrefsNotifier, DeliveryPrefsData>(DeliveryPrefsNotifier.new);
