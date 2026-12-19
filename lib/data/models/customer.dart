import 'json.dart';

/// Входные данные адреса для `POST /me/addresses`, `PATCH /me/addresses/:id` и `POST /chat/start`.
class AddressInput {
  const AddressInput({this.label, this.text, this.landmark, this.lat, this.lng, this.isDefault});

  final String? label;
  final String? text;
  final String? landmark;
  final double? lat;
  final double? lng;
  final bool? isDefault;

  bool get hasPoint => lat != null && lng != null && !(lat == 0 && lng == 0);

  Json toJson({bool includeNulls = false}) {
    final l = label?.trim();
    final t = text?.trim();
    final lm = landmark?.trim();
    return {
      if (includeNulls || (l != null && l.isNotEmpty)) 'label': (l != null && l.isNotEmpty) ? l : null,
      if (t != null && t.isNotEmpty) 'text': t,
      if (includeNulls || (lm != null && lm.isNotEmpty)) 'landmark': (lm != null && lm.isNotEmpty) ? lm : null,
      if (hasPoint) ...{'lat': lat, 'lng': lng} else if (includeNulls) ...{'lat': null, 'lng': null},
      'isDefault': ?isDefault,
    };
  }
}

class Address {
  const Address({
    required this.id,
    this.label,
    required this.text,
    this.landmark,
    this.lat,
    this.lng,
    required this.isDefault,
  });

  final String id;

  /// «Дом», «Работа» или своя подпись (до 30 символов).
  final String? label;
  final String text;

  /// Ориентир (до 200 символов).
  final String? landmark;
  final double? lat;
  final double? lng;
  final bool isDefault;

  bool get hasPoint => lat != null && lng != null && !(lat == 0 && lng == 0);

  String get displayTitle => (label ?? '').trim().isNotEmpty ? label!.trim() : text;

  String get chipLabel {
    final l = (label ?? '').trim();
    if (l.isEmpty) return text;
    if (l.toLowerCase() == text.trim().toLowerCase()) return text;
    return '$l · $text';
  }

  String? get googleMapsUrl => hasPoint ? 'https://www.google.com/maps/search/?api=1&query=$lat,$lng' : null;

  factory Address.fromJson(Json j) => Address(
    id: asString(j['id']),
    label: asStringOrNull(j['label']),
    text: asString(j['text']),
    landmark: asStringOrNull(j['landmark']),
    lat: asDoubleOrNull(j['lat']),
    lng: asDoubleOrNull(j['lng']),
    isDefault: asBool(j['isDefault']),
  );

  Json toJson() => {
    'id': id,
    'label': label,
    'text': text,
    'landmark': landmark,
    'lat': lat,
    'lng': lng,
    'isDefault': isDefault,
  };
}

/// Профиль покупателя (гость или подтверждённый номер).
class CustomerProfile {
  const CustomerProfile({
    required this.id,
    required this.name,
    required this.phone,
    required this.phoneFormatted,
    required this.isGuest,
    this.contactPhone,
    this.orderPhone,
    this.orderPhoneFormatted,
    this.onboarded = false,
    required this.lang,
    required this.notifyStatus,
    required this.notifyPromos,
    required this.addresses,
  });

  final String id;
  final String? name;

  /// Подтверждённый по SMS номер (`992XXXXXXXXX`) или null у гостя.
  final String? phone;

  /// `+992 XX XXX XX XX` или '' у гостя.
  final String phoneFormatted;
  final bool isGuest;

  /// Телефон, указанный клиентом без SMS (ТЗ v2).
  final String? contactPhone;

  /// Телефон для заказов: `contactPhone ?? phone`.
  final String? orderPhone;

  /// Отформатированный телефон для заказов (`+992 XX XXX XX XX`).
  final String? orderPhoneFormatted;

  /// Пройдено ли знакомство (есть имя, телефон и хотя бы один адрес).
  final bool onboarded;

  /// 'ru' | 'tg'
  final String lang;
  final bool notifyStatus;
  final bool notifyPromos;
  final List<Address> addresses;

  /// Есть ли подтверждённый по SMS номер.
  bool get hasPhone => phone != null && phone!.isNotEmpty;

  /// Номер, который подставляется в заказы (`orderPhone ?? contactPhone ?? phone`).
  String? get effectivePhone {
    for (final p in [orderPhone, contactPhone, phone]) {
      if (p != null && p.trim().isNotEmpty) return p.trim();
    }
    return null;
  }

  /// Отформатированный номер для заказов (для показа в профиле/формах).
  String get effectivePhoneFormatted {
    final o = (orderPhoneFormatted ?? '').trim();
    if (o.isNotEmpty) return o;
    return phoneFormatted;
  }

  bool get hasOrderPhone => effectivePhone != null;

  Address? get defaultAddress {
    for (final a in addresses) {
      if (a.isDefault) return a;
    }
    return addresses.isEmpty ? null : addresses.first;
  }

  factory CustomerProfile.fromJson(Json j) {
    final phone = asStringOrNull(j['phone']);
    final phoneFormatted = asString(j['phoneFormatted']);
    final contactPhone = asStringOrNull(j['contactPhone']);
    final orderPhone = asStringOrNull(j['orderPhone']) ?? contactPhone ?? phone;
    final orderPhoneFormatted = asStringOrNull(j['orderPhoneFormatted']) ?? (phoneFormatted.isNotEmpty ? phoneFormatted : null);
    final addresses = asList(j['addresses'], Address.fromJson);
    final name = asStringOrNull(j['name']);
    return CustomerProfile(
      id: asString(j['id']),
      name: name,
      phone: phone,
      phoneFormatted: phoneFormatted,
      isGuest: asBool(j['isGuest'], true),
      contactPhone: contactPhone,
      orderPhone: orderPhone,
      orderPhoneFormatted: orderPhoneFormatted,
      onboarded: j.containsKey('onboarded')
          ? asBool(j['onboarded'])
          : (name != null && name.isNotEmpty && orderPhone != null && orderPhone.isNotEmpty && addresses.isNotEmpty),
      lang: asString(j['lang'], 'ru'),
      notifyStatus: asBool(j['notifyStatus'], true),
      notifyPromos: asBool(j['notifyPromos'], true),
      addresses: addresses,
    );
  }

  Json toJson() => {
    'id': id,
    'name': name,
    'phone': phone,
    'phoneFormatted': phoneFormatted,
    'isGuest': isGuest,
    'contactPhone': contactPhone,
    'orderPhone': orderPhone,
    'orderPhoneFormatted': orderPhoneFormatted,
    'onboarded': onboarded,
    'lang': lang,
    'notifyStatus': notifyStatus,
    'notifyPromos': notifyPromos,
    'addresses': addresses.map((a) => a.toJson()).toList(),
  };
}

/// Ответ /auth/guest, /auth/otp/verify, /auth/refresh.
class TokenPair {
  const TokenPair({required this.accessToken, required this.refreshToken, required this.expiresIn, required this.customer});

  final String accessToken;
  final String refreshToken;
  final int expiresIn;
  final CustomerProfile customer;

  factory TokenPair.fromJson(Json j) => TokenPair(
    accessToken: asString(j['accessToken']),
    refreshToken: asString(j['refreshToken']),
    expiresIn: asInt(j['expiresIn'], 1800),
    customer: CustomerProfile.fromJson(asMap(j['customer'])),
  );
}

/// Ответ /auth/otp/request.
class OtpRequestResult {
  const OtpRequestResult({required this.sent, required this.retryAfter, this.devCode});

  final bool sent;
  final int retryAfter;

  /// Код в демо-режиме SMS.
  final String? devCode;

  factory OtpRequestResult.fromJson(Json j) =>
      OtpRequestResult(sent: asBool(j['sent'], true), retryAfter: asInt(j['retryAfter'], 60), devCode: asStringOrNull(j['devCode']));
}
