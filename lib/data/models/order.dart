import 'customer.dart';
import 'json.dart';
import 'product.dart';
import 'section.dart';

enum OrderStatus {
  listReceived('LIST_RECEIVED'),
  picking('PICKING'),
  awaitingClient('AWAITING_CLIENT'),
  confirmed('CONFIRMED'),
  assembling('ASSEMBLING'),
  withCourier('WITH_COURIER'),
  delivered('DELIVERED'),
  closed('CLOSED'),
  cancelled('CANCELLED');

  const OrderStatus(this.api);

  /// Значение в API, напр. `AWAITING_CLIENT`. Ключ i18n: `status.$api`.
  final String api;

  static OrderStatus fromApi(Object? v) {
    for (final s in values) {
      if (s.api == v) return s;
    }
    return OrderStatus.listReceived;
  }

  /// Заказ ещё в работе.
  bool get isActive => const {listReceived, picking, awaitingClient, confirmed, assembling, withCourier}.contains(this);

  /// Список ещё собирают (экран ожидания).
  bool get isCollecting => this == listReceived || this == picking;

  /// Клиент ещё может отменить сам: курьер не уехал.
  bool get isCancellable => isActive && this != withCourier;

  bool get isFinished => this == delivered || this == closed || this == cancelled;

  String get i18nKey => 'status.$api';
}

enum ItemStatus {
  found('FOUND'),
  review('REVIEW'),
  notFound('NOT_FOUND'),
  unavailable('UNAVAILABLE'),
  removed('REMOVED');

  const ItemStatus(this.api);
  final String api;

  static ItemStatus fromApi(Object? v) {
    for (final s in values) {
      if (s.api == v) return s;
    }
    return ItemStatus.found;
  }

  /// Ключ i18n (app-словарь): `app.itemStatus.$api`.
  String get i18nKey => 'app.itemStatus.$api';
}

/// Когда привезут. [at] == null — «Время доставки сообщит оператор»; [late] — обещанное время прошло.
typedef DeliveryEta = ({DateTime? at, bool late});

/// Обещание времени доставки (`deliverAt`, `deliverInMin`).
class DeliveryPlan {
  const DeliveryPlan({required this.status, this.at, this.inMin});

  final OrderStatus status;

  /// Обещанное время.
  final DateTime? at;

  /// Срок в минутах от подтверждения, пока клиент не подтвердил.
  final int? inMin;

  static const _promised = {OrderStatus.confirmed, OrderStatus.assembling, OrderStatus.withCourier};

  /// null — говорить о времени рано (подбирают) или поздно (доставлен).
  DeliveryEta? eta(DateTime now) {
    final promised = _promised.contains(status);
    if (!promised && status != OrderStatus.awaitingClient) return null;
    var when = at;
    if (!promised && inMin != null) {
      const step = 5 * 60 * 1000;
      final ms = now.millisecondsSinceEpoch + inMin! * 60 * 1000;
      when = DateTime.fromMillisecondsSinceEpoch((ms / step).ceil() * step);
    }
    if (when != null && !when.isAfter(now)) {
      if (promised) return (at: null, late: true);
      when = null; // время прошло, пока клиент проверял заказ: уже не обещаем
    }
    return (at: when, late: false);
  }

  /// У старого API этих полей нет — null: о времени молчим.
  static DeliveryPlan? fromJson(Json j) => j.containsKey('deliverAt')
      ? DeliveryPlan(status: OrderStatus.fromApi(j['status']), at: asDate(j['deliverAt']), inMin: asIntOrNull(j['deliverInMin']))
      : null;
}

/// Что с заказом, к которому можно добавить товары (№75): ещё подбирают; ждём подтверждения клиента; собираем пакет;
/// курьер уже едет — можно только новый заказ.
enum AdditionMode {
  picking,
  awaiting,
  assembling,
  courier;

  static AdditionMode fromApi(Object? v) => values.where((m) => m.name == v).firstOrNull ?? picking;
}

/// Недоставленный заказ клиента (`GET /orders/open`): новые товары — к нему, доставка останется одна.
class OpenOrder {
  const OpenOrder({required this.id, required this.number, required this.token, required this.mode, this.fee});

  final String id;
  final int number;
  final String token;
  final AdditionMode mode;

  /// Сколько стоит ещё одна доставка — из настроек магазина.
  final double? fee;

  factory OpenOrder.fromJson(Json j) => OpenOrder(
    id: asString(j['id']),
    number: asInt(j['number']),
    token: asString(j['token']),
    mode: AdditionMode.fromApi(j['mode']),
    fee: asDoubleOrNull(j['fee']),
  );
}

/// Вариант товара другого бренда в позиции подборки (`OrderItem.variants`).
class ItemVariant {
  const ItemVariant({
    required this.id,
    required this.name,
    this.brand,
    required this.price,
    this.oldPrice,
    required this.unit,
    this.thumb,
    required this.isWeighted,
    required this.selected,
  });

  final String id;
  final String name;
  final String? brand;
  final double price;
  final double? oldPrice;
  final String unit;
  final String? thumb;
  final bool isWeighted;
  final bool selected;

  factory ItemVariant.fromJson(Json j) => ItemVariant(
    id: asString(j['id']),
    name: asString(j['name']),
    brand: asStringOrNull(j['brand']),
    price: asDouble(j['price']),
    oldPrice: asDoubleOrNull(j['oldPrice']),
    unit: asString(j['unit'], Units.pcs),
    thumb: asStringOrNull(j['thumb']),
    isWeighted: asBool(j['isWeighted'], asString(j['unit']) == Units.kg),
    selected: asBool(j['selected']),
  );
}

class OrderItem {
  const OrderItem({
    required this.id,
    required this.position,
    this.sourceLine,
    this.requestedQty,
    this.requestedUnit,
    this.qtyUnclear = false,
    this.productId,
    this.custom = false,
    this.sectionId,
    this.name,
    this.nameRu,
    this.nameTg,
    this.image,
    required this.unit,
    required this.isWeighted,
    required this.price,
    this.oldPrice,
    required this.quantity,
    this.actualQuantity,
    required this.lineTotal,
    required this.status,
    this.score,
    this.note,
    this.alternatives = const [],
    this.variants = const [],
  });

  final String id;
  final int position;
  final String? sourceLine;
  final double? requestedQty;
  final String? requestedUnit;

  /// Товар понятен, а количество нет («лук мешок») — уточнит оператор.
  final bool qtyUnclear;
  final String? productId;

  /// Ручная позиция оператора (ТЗ v2, часть 2): товара нет в каталоге — без брендов и замены.
  final bool custom;
  final String? sectionId;
  final String? name;
  final String? nameRu;
  final String? nameTg;
  final String? image;
  final String unit;
  final bool isWeighted;
  final double price;
  final double? oldPrice;
  final double quantity;
  final double? actualQuantity;
  final double lineTotal;
  final ItemStatus status;
  final double? score;
  final String? note;
  final List<ProductLite> alternatives;
  final List<ItemVariant> variants;

  double get step => qtyStep(isWeighted, unit);
  double get minQty => qtyMin(isWeighted, unit);

  /// Что показать как название: name ?? sourceLine ?? ''.
  String get displayName => name ?? sourceLine ?? '';

  /// То же, с другим количеством и суммой строки.
  OrderItem withQuantity(double quantity, double lineTotal) => OrderItem(
    id: id,
    position: position,
    sourceLine: sourceLine,
    requestedQty: requestedQty,
    requestedUnit: requestedUnit,
    qtyUnclear: qtyUnclear,
    productId: productId,
    custom: custom,
    sectionId: sectionId,
    name: name,
    nameRu: nameRu,
    nameTg: nameTg,
    image: image,
    unit: unit,
    isWeighted: isWeighted,
    price: price,
    oldPrice: oldPrice,
    quantity: quantity,
    actualQuantity: actualQuantity,
    lineTotal: lineTotal,
    status: status,
    score: score,
    note: note,
    alternatives: alternatives,
    variants: variants,
  );

  factory OrderItem.fromJson(Json j) => OrderItem(
    id: asString(j['id']),
    position: asInt(j['position']),
    sourceLine: asStringOrNull(j['sourceLine']),
    requestedQty: asDoubleOrNull(j['requestedQty']),
    requestedUnit: asStringOrNull(j['requestedUnit']),
    qtyUnclear: asBool(j['qtyUnclear']),
    productId: asStringOrNull(j['productId']),
    custom: asBool(j['custom']),
    sectionId: asStringOrNull(j['sectionId']),
    name: asStringOrNull(j['name']),
    nameRu: asStringOrNull(j['nameRu']),
    nameTg: asStringOrNull(j['nameTg']),
    image: asStringOrNull(j['image']),
    unit: asString(j['unit'], Units.pcs),
    isWeighted: asBool(j['isWeighted']),
    price: asDouble(j['price']),
    oldPrice: asDoubleOrNull(j['oldPrice']),
    quantity: asDouble(j['quantity'], 1),
    actualQuantity: asDoubleOrNull(j['actualQuantity']),
    lineTotal: asDouble(j['lineTotal']),
    status: ItemStatus.fromApi(j['status']),
    score: asDoubleOrNull(j['score']),
    note: asStringOrNull(j['note']),
    alternatives: asList(j['alternatives'], ProductLite.fromJson),
    variants: asList(j['variants'], ItemVariant.fromJson),
  );
}

/// Товары, дописанные к подтверждённому заказу: до ответа клиента в заказ и его сумму не входят (№75).
class OrderExtra {
  const OrderExtra({required this.sent, this.sentAt, this.items = const [], this.rest = const [], required this.added, required this.total});

  /// false — оператор проверяет; true — ждём ответа клиента на новую сумму.
  final bool sent;
  final DateTime? sentAt;
  final List<OrderItem> items;

  /// Пока проверяют — оператор ещё подберёт; после — не нашли.
  final List<OrderItem> rest;
  final double added;

  /// Какой станет сумма заказа.
  final double total;

  static OrderExtra? fromJson(Object? v) {
    final j = asMapOrNull(v);
    if (j == null) return null;
    return OrderExtra(
      sent: j['state'] == 'sent',
      sentAt: asDate(j['sentAt']),
      items: asList(j['items'], OrderItem.fromJson),
      rest: asList(j['rest'], OrderItem.fromJson),
      added: asDouble(j['added']),
      total: asDouble(j['total']),
    );
  }
}

class TimelineStep {
  const TimelineStep({required this.status, this.at, required this.done, required this.current});

  final OrderStatus status;
  final DateTime? at;
  final bool done;
  final bool current;

  factory TimelineStep.fromJson(Json j) =>
      TimelineStep(status: OrderStatus.fromApi(j['status']), at: asDate(j['at']), done: asBool(j['done']), current: asBool(j['current']));
}

class OrderCan {
  const OrderCan({this.edit = false, this.confirm = false, this.cancel = false, this.repeat = false});

  final bool edit;
  final bool confirm;
  final bool cancel;
  final bool repeat;

  factory OrderCan.fromJson(Json j) =>
      OrderCan(edit: asBool(j['edit']), confirm: asBool(j['confirm']), cancel: asBool(j['cancel']), repeat: asBool(j['repeat']));
}

/// Ссылки на карту для точки доставки заказа (`OrderView.map`).
class OrderMapLinks {
  const OrderMapLinks({this.google, this.osm});

  final String? google;
  final String? osm;

  String? get preferred => (google ?? '').isNotEmpty ? google : osm;

  factory OrderMapLinks.fromJson(Json j) => OrderMapLinks(
    google: asStringOrNull(j['google']),
    osm: asStringOrNull(j['osm']),
  );
}

/// OrderView (+ поля подборки GET /selections/{token}: isOwner, knownPhone, savedAddresses).
class OrderView {
  const OrderView({
    required this.id,
    required this.number,
    required this.token,
    required this.status,
    this.courierStage,
    required this.channel,
    required this.source,
    required this.lang,
    this.createdAt,
    this.listText,
    this.listPhotos = const [],
    this.listVoice = const [],
    this.listComment,
    this.items = const [],
    this.notFound = const [],
    this.picking,
    this.sections = const [],
    required this.itemsTotal,
    required this.deliveryFee,
    this.pickup = false,
    this.needsTruck = false,
    this.truckFee,
    required this.total,
    required this.hasWeighted,
    required this.weightPending,
    this.address,
    this.landmark,
    this.lat,
    this.lng,
    this.map,
    this.contactName,
    this.phone,
    this.phone2,
    this.courierComment,
    this.paymentMethod,
    this.cancelReason,
    this.cancelledByClient = false,
    this.selectionSentAt,
    this.confirmedAt,
    this.deliveredAt,
    this.timeline = const [],
    this.answer,
    this.answerLate = false,
    this.delivery,
    this.extra,
    this.can = const OrderCan(),
    this.courierName,
    this.courierPhone,
    this.isOwner = false,
    this.knownPhone,
    this.savedAddresses = const [],
  });

  final String id;
  final int number;
  final String token;
  final OrderStatus status;

  /// ASSIGNED | ACCEPTED | ON_THE_WAY
  final String? courierStage;
  final String channel;

  /// LIST | CART
  final String source;
  final String lang;
  final DateTime? createdAt;
  final String? listText;
  final List<String> listPhotos;

  /// Список голосом: записи, которые слушает оператор. У старого API нет.
  final List<ListVoice> listVoice;
  final String? listComment;

  /// FOUND | REVIEW | REMOVED
  final List<OrderItem> items;

  /// NOT_FOUND | UNAVAILABLE
  final List<OrderItem> notFound;

  /// Строки без товара подбирает оператор (или подбирал, пока заказ не отменили). У старого API нет.
  final bool? picking;
  final List<OrderSection> sections;
  final double itemsTotal;
  final double deliveryFee;

  /// «Самовывоз»: клиент забрал заказ сам, доставки в сумме нет.
  final bool pickup;
  final bool needsTruck;
  final double? truckFee;
  final double total;
  final bool hasWeighted;
  final bool weightPending;
  final String? address;
  final String? landmark;
  final double? lat;
  final double? lng;
  final OrderMapLinks? map;
  final String? contactName;
  final String? phone;
  final String? phone2;
  final String? courierComment;

  /// CASH | TRANSFER | null
  final String? paymentMethod;
  final String? cancelReason;

  /// Отменил сам клиент, а не магазин.
  final bool cancelledByClient;
  final DateTime? selectionSentAt;
  final DateTime? confirmedAt;
  final DateTime? deliveredAt;
  final List<TimelineStep> timeline;

  /// Пока оператор подбирает: «Ответим примерно за 15 минут» или когда откроемся (у старого API нет).
  final String? answer;

  /// Ждёт вдвое дольше обещанного: оператор задерживается, предлагаем написать в чат.
  final bool answerLate;

  /// Время доставки; null — у старого API.
  final DeliveryPlan? delivery;

  /// Дописанное к подтверждённому заказу.
  final OrderExtra? extra;
  final OrderCan can;
  final String? courierName;
  final String? courierPhone;

  // Только у подборки.
  final bool isOwner;
  final String? knownPhone;
  final List<Address> savedAddresses;

  /// Строки [notFound] ждут оператора, а не «не нашли».
  bool get linesPending => picking ?? status.isCollecting;

  List<OrderItem> get activeItems => items.where((i) => i.status != ItemStatus.removed).toList();
  List<OrderItem> get removedItems => items.where((i) => i.status == ItemStatus.removed).toList();

  factory OrderView.fromJson(Json j) => OrderView(
    id: asString(j['id']),
    number: asInt(j['number']),
    token: asString(j['token']),
    status: OrderStatus.fromApi(j['status']),
    courierStage: asStringOrNull(j['courierStage']),
    channel: asString(j['channel']),
    source: asString(j['source'], 'LIST'),
    lang: asString(j['lang'], 'ru'),
    createdAt: asDate(j['createdAt']),
    listText: asStringOrNull(j['listText']),
    listVoice: [for (final v in asList(j['listVoice'], ListVoice.fromJson)) if (v.url.isNotEmpty) v],
    listPhotos: (j['listPhotos'] is List)
        ? (j['listPhotos'] as List).map((e) => e is Map ? asString(e['url']) : asString(e)).where((s) => s.isNotEmpty).toList()
        : const [],
    listComment: asStringOrNull(j['listComment']),
    items: asList(j['items'], OrderItem.fromJson),
    notFound: asList(j['notFound'], OrderItem.fromJson),
    picking: j['picking'] == null ? null : asBool(j['picking']),
    sections: asList(j['sections'], OrderSection.fromJson),
    itemsTotal: asDouble(j['itemsTotal']),
    deliveryFee: asDouble(j['deliveryFee']),
    pickup: asBool(j['pickup']),
    needsTruck: asBool(j['needsTruck']),
    truckFee: asDoubleOrNull(j['truckFee']),
    total: asDouble(j['total']),
    hasWeighted: asBool(j['hasWeighted']),
    weightPending: asBool(j['weightPending']),
    address: asStringOrNull(j['address']),
    landmark: asStringOrNull(j['landmark']),
    lat: asDoubleOrNull(j['lat']),
    lng: asDoubleOrNull(j['lng']),
    map: asMapOrNull(j['map']) == null ? null : OrderMapLinks.fromJson(asMap(j['map'])),
    contactName: asStringOrNull(j['contactName']),
    phone: asStringOrNull(j['phone']),
    phone2: asStringOrNull(j['phone2']),
    courierComment: asStringOrNull(j['courierComment']),
    paymentMethod: asStringOrNull(j['paymentMethod']),
    cancelReason: asStringOrNull(j['cancelReason']),
    cancelledByClient: asBool(j['cancelledByClient']),
    selectionSentAt: asDate(j['selectionSentAt']),
    confirmedAt: asDate(j['confirmedAt']),
    deliveredAt: asDate(j['deliveredAt']),
    timeline: asList(j['timeline'], TimelineStep.fromJson),
    answer: asStringOrNull(j['answer']),
    answerLate: asBool(j['answerLate']),
    delivery: DeliveryPlan.fromJson(j),
    extra: OrderExtra.fromJson(j['extra']),
    can: OrderCan.fromJson(asMap(j['can'])),
    courierName: asStringOrNull(asMapOrNull(j['courier'])?['name']),
    courierPhone: asStringOrNull(asMapOrNull(j['courier'])?['phone']),
    isOwner: asBool(j['isOwner']),
    knownPhone: asStringOrNull(j['knownPhone']),
    savedAddresses: asList(j['savedAddresses'], Address.fromJson),
  );
}

/// Строка истории GET /orders.
/// Голосовая запись списка.
class ListVoice {
  const ListVoice({required this.url, this.duration});

  final String url;
  final int? duration;

  factory ListVoice.fromJson(Json j) => ListVoice(url: asString(j['url']), duration: asDoubleOrNull(j['duration'])?.round());
}

class OrderListItem {
  const OrderListItem({
    required this.id,
    required this.number,
    required this.status,
    required this.channel,
    this.createdAt,
    required this.total,
    required this.itemsCount,
    this.preview = const [],
    required this.title,
    required this.canRepeat,
    this.delivery,
    this.extraSent = false,
    this.voice = false,
  });

  final String id;
  final int number;
  final OrderStatus status;
  final String channel;
  final DateTime? createdAt;
  final double total;
  final int itemsCount;
  final List<String> preview;
  final String title;
  final bool canRepeat;
  final DeliveryPlan? delivery;

  /// Дописали к подтверждённому заказу: ждём ответа клиента на новую сумму.
  final bool extraSent;

  /// Список отправлен голосом.
  final bool voice;

  /// Ход за клиентом: проверить заказ или новую сумму.
  bool get waitsClient => status == OrderStatus.awaitingClient || extraSent;

  factory OrderListItem.fromJson(Json j) => OrderListItem(
    id: asString(j['id']),
    number: asInt(j['number']),
    status: OrderStatus.fromApi(j['status']),
    channel: asString(j['channel']),
    createdAt: asDate(j['createdAt']),
    total: asDouble(j['total']),
    itemsCount: asInt(j['itemsCount']),
    preview: asStringList(j['preview']),
    title: asString(j['title']),
    canRepeat: asBool(j['canRepeat']),
    delivery: DeliveryPlan.fromJson(j),
    extraSent: j['extra'] == 'sent',
    voice: asBool(j['voice']),
  );
}

/// Товары прошлого заказа строками для списка (`GET /orders/{id}/lines`).
class RepeatLines {
  const RepeatLines({required this.id, required this.number, required this.text});

  final String id;
  final int number;

  /// По товару в строке; пусто — в том заказе ничего не осталось.
  final String text;

  factory RepeatLines.fromJson(Json j) => RepeatLines(id: asString(j['id']), number: asInt(j['number']), text: asString(j['text']));
}

class OrderListPage {
  const OrderListPage({required this.items, required this.total, required this.page, required this.pages});

  final List<OrderListItem> items;
  final int total;
  final int page;
  final int pages;

  bool get hasMore => page < pages;

  factory OrderListPage.fromJson(Json j) => OrderListPage(
    items: asList(j['items'], OrderListItem.fromJson),
    total: asInt(j['total']),
    page: asInt(j['page'], 1),
    pages: asInt(j['pages'], 1),
  );
}

/// Элемент `changes` в 409 PRICES_CHANGED.
class PriceChange {
  const PriceChange({required this.itemId, required this.name, required this.kind, this.oldPrice, this.newPrice});

  final String itemId;
  final String name;

  /// price | unavailable
  final String kind;
  final double? oldPrice;
  final double? newPrice;

  bool get isUnavailable => kind == 'unavailable';

  factory PriceChange.fromJson(Json j) => PriceChange(
    itemId: asString(j['itemId']),
    name: asString(j['name']),
    kind: asString(j['kind'], 'price'),
    oldPrice: asDoubleOrNull(j['oldPrice']),
    newPrice: asDoubleOrNull(j['newPrice']),
  );
}

/// Событие сокета `order:changed`.
class OrderChangedEvent {
  const OrderChangedEvent({required this.id, required this.number, required this.status, this.courierStage, required this.total});

  final String id;
  final int number;
  final OrderStatus status;
  final String? courierStage;
  final double total;

  factory OrderChangedEvent.fromJson(Json j) => OrderChangedEvent(
    id: asString(j['id']),
    number: asInt(j['number']),
    status: OrderStatus.fromApi(j['status']),
    courierStage: asStringOrNull(j['courierStage']),
    total: asDouble(j['total']),
  );
}
