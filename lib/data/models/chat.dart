import 'customer.dart';
import 'json.dart';
import 'service_request.dart';
import 'settings.dart';

class ChatAttachment {
  const ChatAttachment({required this.url, this.kind = 'image', this.duration, this.mime});

  final String url;

  /// `image` | `audio`
  final String kind;

  /// Длительность голосового в секундах (только для `audio`).
  final int? duration;
  final String? mime;

  bool get isAudio => kind == 'audio';
  bool get isImage => kind != 'audio';

  factory ChatAttachment.fromJson(Json j) => ChatAttachment(
    url: asString(j['url']),
    kind: asString(j['kind'], 'image'),
    duration: asIntOrNull(j['duration']),
    mime: asStringOrNull(j['mime']),
  );
}

class ChatMeta {
  const ChatMeta({
    this.kind,
    this.orderId,
    this.requestId,
    this.status,
    this.token,
    this.total,
    this.count,
    this.number,
    this.address,
    this.landmark,
    this.note,
    this.links,
    this.mapUrl,
    this.event,
    this.state,
    this.orderNumber,
    this.canAdd = true,
    this.resultOrderId,
    this.resultOrderNumber,
  });

  /// selection | address | status | autoreply | addition | ...
  final String? kind;
  final String? orderId;
  final String? requestId;
  final String? status;
  final String? token;
  final double? total;
  final int? count;

  /// Карточка «Адрес найден» (`kind == 'address'`).
  final int? number;
  final String? address;
  final String? landmark;
  final String? note;
  final MapLinksData? links;
  final String? mapUrl;

  /// Автоответ (`kind == 'autoreply'`): `accepted` — список принят, `added` — товары добавлены к заказу.
  final String? event;

  /// Клиент прислал товары, а заказ ещё подбирают (`kind == 'addition'`): pending | working | added | new.
  final String? state;
  final int? orderNumber;

  /// К этому заказу ещё можно добавить; false — остался только новый заказ.
  final bool canAdd;

  /// Куда товары попали в итоге.
  final String? resultOrderId;
  final int? resultOrderNumber;

  bool get isAddition => kind == 'addition' && (orderId ?? '').isNotEmpty;

  /// Новый статус заказа «подтверждён» (`kind == 'status'`).
  bool get isConfirmedStatus => kind == 'status' && status == 'CONFIRMED';

  bool get isSelection => kind == 'selection' && token != null && token!.isNotEmpty;
  bool get isAddress => kind == 'address' && (address ?? '').isNotEmpty;
  bool get isRequest => requestId != null && requestId!.isNotEmpty;

  factory ChatMeta.fromJson(Json j) => ChatMeta(
    kind: asStringOrNull(j['kind']),
    orderId: asStringOrNull(j['orderId']),
    requestId: asStringOrNull(j['requestId']),
    status: asStringOrNull(j['status']),
    token: asStringOrNull(j['token']),
    total: asDoubleOrNull(j['total']),
    count: asIntOrNull(j['count']),
    number: asIntOrNull(j['number']),
    address: asStringOrNull(j['address']),
    landmark: asStringOrNull(j['landmark']),
    note: asStringOrNull(j['note']),
    links: MapLinksData.fromJsonOrNull(j['links']),
    mapUrl: asStringOrNull(j['mapUrl']),
    event: asStringOrNull(j['event']),
    state: asStringOrNull(j['state']),
    orderNumber: asIntOrNull(j['orderNumber']),
    canAdd: asBool(j['canAdd'], true),
    resultOrderId: asStringOrNull(j['resultOrderId']),
    resultOrderNumber: asIntOrNull(j['resultOrderNumber']),
  );
}

/// Последний выполненный заказ для кнопки «Повторить прошлый заказ» (`GET /chat`).
class ChatLastOrder {
  const ChatLastOrder({
    required this.id,
    required this.number,
    required this.status,
    required this.statusLabel,
    this.canRepeat = true,
    this.createdAt,
  });

  final String id;
  final int number;
  final String status;
  final String statusLabel;
  final bool canRepeat;
  final DateTime? createdAt;

  factory ChatLastOrder.fromJson(Json j) => ChatLastOrder(
    id: asString(j['id']),
    number: asInt(j['number']),
    status: asString(j['status']),
    statusLabel: asString(j['statusLabel']),
    canRepeat: asBool(j['canRepeat'], true),
    createdAt: asDate(j['createdAt']),
  );
}

/// MessageView.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.direction,
    required this.author,
    this.staffName,
    this.text,
    this.attachments = const [],
    this.meta,
    this.orderId,
    this.error,
    this.createdAt,
  });

  final String id;
  final String conversationId;

  /// IN (от клиента) | OUT
  final String direction;

  /// CUSTOMER | STAFF | BOT
  final String author;
  final String? staffName;
  final String? text;
  final List<ChatAttachment> attachments;
  final ChatMeta? meta;
  final String? orderId;
  final String? error;
  final DateTime? createdAt;

  /// Сообщение покупателя (правый пузырь).
  bool get isMine => direction == 'IN';
  bool get isBot => author == 'BOT';

  factory ChatMessage.fromJson(Json j) => ChatMessage(
    id: asString(j['id']),
    conversationId: asString(j['conversationId']),
    direction: asString(j['direction'], 'OUT'),
    author: asString(j['author'], 'STAFF'),
    staffName: asStringOrNull(asMapOrNull(j['staff'])?['name']),
    text: asStringOrNull(j['text']),
    attachments: asList(j['attachments'], ChatAttachment.fromJson),
    meta: asMapOrNull(j['meta']) == null ? null : ChatMeta.fromJson(asMap(j['meta'])),
    orderId: asStringOrNull(j['orderId']),
    error: asStringOrNull(j['error']),
    createdAt: asDate(j['createdAt']),
  );
}

/// GET /chat (и POST /chat/start — started=true).
class ChatState {
  const ChatState({
    required this.started,
    this.needsOnboarding = false,
    this.conversationId,
    this.name,
    this.phone,
    this.addresses = const [],
    this.lastOrder,
    this.messages = const [],
    this.addressHelp,
    this.work,
  });

  final bool started;

  /// ТЗ v2: нужно ли знакомство (нет имени, телефона или адреса).
  final bool needsOnboarding;
  final String? conversationId;
  final String? name;
  final String? phone;
  final List<Address> addresses;
  final ChatLastOrder? lastOrder;
  final List<ChatMessage> messages;

  /// slug включённого раздела «Помощь с адресом» (null — раздел выключен).
  final String? addressHelp;
  final WorkStatus? work;

  ChatState copyWith({
    bool? started,
    bool? needsOnboarding,
    String? conversationId,
    String? name,
    String? phone,
    List<Address>? addresses,
    ChatLastOrder? lastOrder,
    List<ChatMessage>? messages,
    String? addressHelp,
    WorkStatus? work,
  }) => ChatState(
    started: started ?? this.started,
    needsOnboarding: needsOnboarding ?? this.needsOnboarding,
    conversationId: conversationId ?? this.conversationId,
    name: name ?? this.name,
    phone: phone ?? this.phone,
    addresses: addresses ?? this.addresses,
    lastOrder: lastOrder ?? this.lastOrder,
    messages: messages ?? this.messages,
    addressHelp: addressHelp ?? this.addressHelp,
    work: work ?? this.work,
  );

  factory ChatState.fromJson(Json j) {
    final started = asBool(j['started'], j['conversationId'] != null);
    final last = asMapOrNull(j['lastOrder']);
    return ChatState(
      started: started,
      needsOnboarding: j.containsKey('needsOnboarding') ? asBool(j['needsOnboarding']) : !started,
      conversationId: asStringOrNull(j['conversationId']),
      name: asStringOrNull(j['name']),
      phone: asStringOrNull(j['phone']),
      addresses: asList(j['addresses'], Address.fromJson),
      lastOrder: last == null ? null : ChatLastOrder.fromJson(last),
      messages: asList(j['messages'], ChatMessage.fromJson),
      addressHelp: asStringOrNull(j['addressHelp']),
      work: asMapOrNull(j['work']) == null ? null : WorkStatus.fromJson(asMap(j['work'])),
    );
  }
}

/// POST /chat/messages → `{kind:"list", orderId, messages}` | `{kind:"message", messages}` |
/// `{kind:"ask", messages}` — заказ ещё подбирают, под сообщением кнопки «Добавить к заказу» и «Новый заказ».
class ChatSendResult {
  const ChatSendResult({required this.kind, this.orderId, this.messages = const []});

  final String kind;
  final String? orderId;
  final List<ChatMessage> messages;

  bool get isList => kind == 'list';

  factory ChatSendResult.fromJson(Json j) => ChatSendResult(
    kind: asString(j['kind'], 'message'),
    orderId: asStringOrNull(j['orderId']),
    messages: asList(j['messages'], ChatMessage.fromJson),
  );
}

/// Telegram-ссылка для уведомлений о заказах (`GET /chat/notify`).
class TelegramNotify {
  const TelegramNotify({required this.url, required this.linked});

  final String url;
  final bool linked;

  factory TelegramNotify.fromJson(Json j) => TelegramNotify(
    url: asString(j['url']),
    linked: asBool(j['linked']),
  );
}

/// Состояние внешних уведомлений (`GET /chat/notify`).
class NotifyState {
  const NotifyState({this.telegram});

  final TelegramNotify? telegram;

  factory NotifyState.fromJson(Json j) {
    final tg = asMapOrNull(j['telegram']);
    final url = tg == null ? '' : asString(tg['url']);
    return NotifyState(
      telegram: tg != null && url.isNotEmpty ? TelegramNotify.fromJson(tg) : null,
    );
  }
}
