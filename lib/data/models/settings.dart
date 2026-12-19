import 'json.dart';

class WorkHours {
  const WorkHours({required this.day, required this.enabled, required this.open, required this.close});

  /// 0 = воскресенье.
  final int day;
  final bool enabled;

  /// 'HH:mm'
  final String open;
  final String close;

  factory WorkHours.fromJson(Json j) =>
      WorkHours(day: asInt(j['day']), enabled: asBool(j['enabled']), open: asString(j['open']), close: asString(j['close']));
}

/// Текущий режим работы операторов.
class WorkStatus {
  const WorkStatus({required this.isOpen, this.opensAt, this.opensDay});

  final bool isOpen;

  /// 'HH:mm' или null.
  final String? opensAt;

  /// today | tomorrow | later | null. Ключ i18n: `chat.opens.$opensDay`.
  final String? opensDay;

  factory WorkStatus.fromJson(Json j) =>
      WorkStatus(isOpen: asBool(j['isOpen'], true), opensAt: asStringOrNull(j['opensAt']), opensDay: asStringOrNull(j['opensDay']));
}

class StoreInfo {
  const StoreInfo({
    this.name = '',
    this.phone = '',
    this.address = '',
    this.email = '',
    this.instagram = '',
    this.whatsapp = '',
    this.telegram = '',
    this.appStoreUrl = '',
    this.googlePlayUrl = '',
  });

  final String name;
  final String phone;
  final String address;
  final String email;
  final String instagram;
  final String whatsapp;
  final String telegram;
  final String appStoreUrl;
  final String googlePlayUrl;

  factory StoreInfo.fromJson(Json j) => StoreInfo(
    name: asString(j['name']),
    phone: asString(j['phone']),
    address: asString(j['address']),
    email: asString(j['email']),
    instagram: asString(j['instagram']),
    whatsapp: asString(j['whatsapp']),
    telegram: asString(j['telegram']),
    appStoreUrl: asString(j['appStoreUrl']),
    googlePlayUrl: asString(j['googlePlayUrl']),
  );
}

/// GET /settings/public.
class PublicSettings {
  const PublicSettings({
    required this.deliveryFee,
    this.bannerIntervalSec = 5,
    this.workHours = const [],
    this.work = const WorkStatus(isOpen: true),
    this.store = const StoreInfo(),
    this.greetingRu = '',
    this.greetingTg = '',
    this.raw = const {},
  });

  final double deliveryFee;
  final int bannerIntervalSec;
  final List<WorkHours> workHours;
  final WorkStatus work;
  final StoreInfo store;
  final String greetingRu;
  final String greetingTg;

  /// Полный ответ (для полей, которых нет в модели).
  final Json raw;

  String greeting(String lang) => lang == 'tg' && greetingTg.isNotEmpty ? greetingTg : greetingRu;

  factory PublicSettings.fromJson(Json j) => PublicSettings(
    deliveryFee: asDouble(j['deliveryFee']),
    bannerIntervalSec: asInt(j['bannerIntervalSec'], 5).clamp(2, 30),
    workHours: asList(j['workHours'], WorkHours.fromJson),
    work: WorkStatus.fromJson(asMap(j['work'])),
    store: StoreInfo.fromJson(asMap(j['store'])),
    greetingRu: asString(asMap(j['greeting'])['ru']),
    greetingTg: asString(asMap(j['greeting'])['tg']),
    raw: j,
  );
}

/// GET /pages/{slug}: delivery | contacts | privacy | offer.
class InfoPage {
  const InfoPage({
    required this.slug,
    required this.titleRu,
    required this.titleTg,
    required this.bodyRu,
    required this.bodyTg,
    this.updatedAt,
  });

  final String slug;
  final String titleRu;
  final String titleTg;
  final String bodyRu;
  final String bodyTg;
  final DateTime? updatedAt;

  String title(String lang) => lang == 'tg' && titleTg.isNotEmpty ? titleTg : titleRu;
  String body(String lang) => lang == 'tg' && bodyTg.isNotEmpty ? bodyTg : bodyRu;

  factory InfoPage.fromJson(Json j) => InfoPage(
    slug: asString(j['slug']),
    titleRu: asString(j['titleRu']),
    titleTg: asString(j['titleTg']),
    bodyRu: asString(j['bodyRu']),
    bodyTg: asString(j['bodyTg']),
    updatedAt: asDate(j['updatedAt']),
  );
}
