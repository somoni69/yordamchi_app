import 'json.dart';

/// Статус заявки на услугу / помощь с адресом (`GET /requests/:id`).
enum RequestStatus {
  newRequest('NEW'),
  clarifying('CLARIFYING'),
  assigned('ASSIGNED'),
  inProgress('IN_PROGRESS'),
  answered('ANSWERED'),
  done('DONE'),
  cancelled('CANCELLED');

  const RequestStatus(this.api);

  final String api;

  bool get isOpen =>
      this == newRequest || this == clarifying || this == assigned || this == inProgress || this == answered;

  bool get isWaiting => this == newRequest || this == clarifying;

  bool isWaitingFor(String form) =>
      form == 'ADDRESS' ? (this == newRequest || this == inProgress) : (this == newRequest || this == clarifying);

  static RequestStatus fromApi(Object? v) => switch (v) {
    'CLARIFYING' => clarifying,
    'ASSIGNED' => assigned,
    'IN_PROGRESS' => inProgress,
    'ANSWERED' => answered,
    'DONE' => done,
    'CANCELLED' => cancelled,
    _ => newRequest,
  };
}

/// Четыре понятных клиенту шага заявки на услугу (ключ `request.steps.*`): «Мастер назначен» и «В работе» для него одно и то же.
/// Отменённая показывается отдельной плашкой.
const List<(String, List<RequestStatus>)> requestSteps = [
  ('got', [RequestStatus.newRequest]),
  ('clarify', [RequestStatus.clarifying]),
  ('master', [RequestStatus.assigned, RequestStatus.inProgress]),
  ('ready', [RequestStatus.done]),
];

/// Шаги «Помощи с адресом»: оператор ищет, отвечает адресом, затем закрывает заявку.
const List<(String, List<RequestStatus>)> addressSteps = [
  ('got', [RequestStatus.newRequest]),
  ('clarify', [RequestStatus.inProgress]),
  ('address', [RequestStatus.answered]),
  ('ready', [RequestStatus.done]),
];

/// Вид заявки «Помощь с адресом».
enum AddressKind {
  whereAmI('WHERE_AM_I'),
  findPlace('FIND_PLACE');

  const AddressKind(this.api);

  final String api;

  static AddressKind? fromApi(Object? v) => switch (v) {
    'WHERE_AM_I' => whereAmI,
    'FIND_PLACE' => findPlace,
    _ => null,
  };

  /// Query-параметр `/section/:slug?kind=where|find`.
  static AddressKind? fromQuery(String? v) => switch (v?.toLowerCase().trim()) {
    'where' || 'where_am_i' => whereAmI,
    'find' || 'find_place' => findPlace,
    _ => null,
  };
}

/// Ссылки на карты, построенные сервером по координатам (`links`).
class MapLinksData {
  const MapLinksData({required this.google, required this.dgis, required this.osm});

  final String google;
  final String dgis;
  final String osm;

  bool get hasAny => dgis.isNotEmpty || google.isNotEmpty || osm.isNotEmpty;

  factory MapLinksData.fromJson(Json j) => MapLinksData(
    google: asString(j['google']),
    dgis: asString(j['dgis']),
    osm: asString(j['osm']),
  );

  static MapLinksData? fromJsonOrNull(Object? v) {
    final m = asMapOrNull(v);
    if (m == null) return null;
    final links = MapLinksData.fromJson(m);
    return links.hasAny ? links : null;
  }
}

/// Ответ оператора по «Помощи с адресом».
class AddressAnswer {
  const AddressAnswer({
    required this.address,
    this.landmark,
    this.note,
    this.lat,
    this.lng,
    this.links,
    this.mapUrl,
    this.at,
  });

  final String address;
  final String? landmark;
  final String? note;
  final double? lat;
  final double? lng;
  final MapLinksData? links;
  final String? mapUrl;
  final DateTime? at;

  factory AddressAnswer.fromJson(Json j) => AddressAnswer(
    address: asString(j['address']),
    landmark: asStringOrNull(j['landmark']),
    note: asStringOrNull(j['note']),
    lat: asDoubleOrNull(j['lat']),
    lng: asDoubleOrNull(j['lng']),
    links: MapLinksData.fromJsonOrNull(j['links']),
    mapUrl: asStringOrNull(j['mapUrl']),
    at: asDate(j['at']),
  );
}

class RequestSectionInfo {
  const RequestSectionInfo({this.id = '', required this.slug, required this.name, this.icon = 'wrench'});

  final String id;
  final String slug;
  final String name;
  final String icon;

  factory RequestSectionInfo.fromJson(Json j) => RequestSectionInfo(
    id: asString(j['id']),
    slug: asString(j['slug']),
    name: asString(j['name']),
    icon: asString(j['icon'], 'wrench'),
  );
}

class RequestCategoryInfo {
  const RequestCategoryInfo({required this.id, required this.name});

  final String id;
  final String name;

  factory RequestCategoryInfo.fromJson(Json j) => RequestCategoryInfo(
    id: asString(j['id']),
    name: asString(j['name']),
  );
}

class RequestMaster {
  const RequestMaster({required this.name, required this.phone, required this.tel});

  final String name;
  final String phone;
  final String tel;

  factory RequestMaster.fromJson(Json j) => RequestMaster(
    name: asString(j['name']),
    phone: asString(j['phone']),
    tel: asString(j['tel'], asString(j['phone'])),
  );
}

class RequestHistoryEntry {
  const RequestHistoryEntry({required this.status, required this.label, this.note, this.at});

  final RequestStatus status;
  final String label;
  final String? note;
  final DateTime? at;

  factory RequestHistoryEntry.fromJson(Json j) => RequestHistoryEntry(
    status: RequestStatus.fromApi(j['status']),
    label: asString(j['label']),
    note: asStringOrNull(j['note']),
    at: asDate(j['at']),
  );
}

/// «Вид для клиента» (`GET /requests/:id`).
class ServiceRequest {
  const ServiceRequest({
    required this.id,
    required this.number,
    required this.form,
    required this.status,
    required this.statusLabel,
    this.answerText,
    this.answerLate = false,
    this.cancelledByClient = false,
    required this.section,
    this.category,
    required this.description,
    this.addressKind,
    this.destination,
    this.answer,
    this.photos = const [],
    this.address,
    this.landmark,
    this.lat,
    this.lng,
    this.preferredTime,
    required this.contactName,
    required this.phone,
    this.master,
    this.visitAt,
    this.visitText,
    this.priceNote,
    this.finalAmount,
    this.cancelReason,
    this.canCancel = false,
    this.canReply = false,
    this.history = const [],
    this.createdAt,
    this.updatedAt,
    this.closedAt,
  });

  final String id;
  final int number;
  final String form;
  final RequestStatus status;
  final String statusLabel;

  /// Пока оператор не ответил: «Ответим примерно за 15 минут» или когда откроемся (у старого API нет).
  final String? answerText;

  /// Ждёт вдвое дольше обещанного: предлагаем написать в чат.
  final bool answerLate;

  /// Отменил сам клиент, а не магазин.
  final bool cancelledByClient;
  final RequestSectionInfo section;
  final RequestCategoryInfo? category;
  final String description;
  final AddressKind? addressKind;
  final String? destination;
  final AddressAnswer? answer;
  final List<String> photos;

  /// У «Помощи с адресом» — null: адрес клиента не нужен.
  final String? address;
  final String? landmark;
  final double? lat;
  final double? lng;
  final String? preferredTime;
  final String contactName;
  final String phone;
  final RequestMaster? master;
  final DateTime? visitAt;
  final String? visitText;
  final String? priceNote;
  final double? finalAmount;
  final String? cancelReason;
  final bool canCancel;
  final bool canReply;
  final List<RequestHistoryEntry> history;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? closedAt;

  bool get isAddress => form == 'ADDRESS';

  factory ServiceRequest.fromJson(Json j) => ServiceRequest(
    id: asString(j['id']),
    number: asInt(j['number']),
    form: asString(j['form'], 'SERVICE'),
    status: RequestStatus.fromApi(j['status']),
    statusLabel: asString(j['statusLabel']),
    answerText: asStringOrNull(j['answerText']),
    answerLate: asBool(j['answerLate']),
    cancelledByClient: asBool(j['cancelledByClient']),
    section: RequestSectionInfo.fromJson(asMap(j['section'])),
    category: asMapOrNull(j['category']) == null ? null : RequestCategoryInfo.fromJson(asMap(j['category'])),
    description: asString(j['description']),
    addressKind: AddressKind.fromApi(j['addressKind']),
    destination: asStringOrNull(j['destination']),
    answer: asMapOrNull(j['answer']) == null ? null : AddressAnswer.fromJson(asMap(j['answer'])),
    photos: asStringList(j['photos']),
    address: asStringOrNull(j['address']),
    landmark: asStringOrNull(j['landmark']),
    lat: asDoubleOrNull(j['lat']),
    lng: asDoubleOrNull(j['lng']),
    preferredTime: asStringOrNull(j['preferredTime']),
    contactName: asString(j['contactName']),
    phone: asString(j['phone']),
    master: asMapOrNull(j['master']) == null ? null : RequestMaster.fromJson(asMap(j['master'])),
    visitAt: asDate(j['visitAt']),
    visitText: asStringOrNull(j['visitText']),
    priceNote: asStringOrNull(j['priceNote']),
    finalAmount: asDoubleOrNull(j['finalAmount']),
    cancelReason: asStringOrNull(j['cancelReason']),
    canCancel: asBool(j['canCancel']),
    canReply: asBool(j['canReply']),
    history: asList(j['history'], RequestHistoryEntry.fromJson),
    createdAt: asDate(j['createdAt']),
    updatedAt: asDate(j['updatedAt']),
    closedAt: asDate(j['closedAt']),
  );
}

/// Строка списка «Мои заявки» (`GET /requests`).
class RequestListItem {
  const RequestListItem({
    required this.id,
    required this.number,
    required this.form,
    required this.status,
    required this.statusLabel,
    required this.section,
    this.category,
    required this.description,
    this.addressKind,
    this.destination,
    this.answerAddress,
    this.masterName,
    this.visitAt,
    this.visitText,
    this.createdAt,
  });

  final String id;
  final int number;
  final String form;
  final RequestStatus status;
  final String statusLabel;
  final RequestSectionInfo section;
  final String? category;
  final String description;
  final AddressKind? addressKind;
  final String? destination;
  final String? answerAddress;
  final String? masterName;
  final DateTime? visitAt;
  final String? visitText;
  final DateTime? createdAt;

  bool get isAddress => form == 'ADDRESS';

  factory RequestListItem.fromJson(Json j) => RequestListItem(
    id: asString(j['id']),
    number: asInt(j['number']),
    form: asString(j['form'], 'SERVICE'),
    status: RequestStatus.fromApi(j['status']),
    statusLabel: asString(j['statusLabel']),
    section: RequestSectionInfo.fromJson(asMap(j['section'])),
    category: asStringOrNull(j['category']),
    description: asString(j['description']),
    addressKind: AddressKind.fromApi(j['addressKind']),
    destination: asStringOrNull(j['destination']),
    answerAddress: asStringOrNull(j['answerAddress']),
    masterName: asStringOrNull(j['masterName']),
    visitAt: asDate(j['visitAt']),
    visitText: asStringOrNull(j['visitText']),
    createdAt: asDate(j['createdAt']),
  );
}

class RequestListPage {
  const RequestListPage({required this.items, required this.total, required this.page, required this.pages});

  final List<RequestListItem> items;
  final int total;
  final int page;
  final int pages;

  factory RequestListPage.fromJson(Json j) => RequestListPage(
    items: asList(j['items'], RequestListItem.fromJson),
    total: asInt(j['total']),
    page: asInt(j['page'], 1),
    pages: asInt(j['pages'], 1),
  );
}

/// Событие сокета `request:changed`.
class RequestChangedEvent {
  const RequestChangedEvent({required this.id, this.status});

  final String id;
  final RequestStatus? status;

  factory RequestChangedEvent.fromJson(Json j) => RequestChangedEvent(
    id: asString(j['id']),
    status: j['status'] == null ? null : RequestStatus.fromApi(j['status']),
  );
}
