import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/api/delivery_prefs.dart';
import 'package:yordamchi/core/format/format.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/core/storage.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/chat/chat_controller.dart';
import 'package:yordamchi/features/chat/chat_screen.dart';
import 'package:yordamchi/features/chat/chat_widgets.dart';
import 'package:yordamchi/features/orders/orders_providers.dart';

import 'account_test_utils.dart';

final _messagesJson = <Map<String, dynamic>>[
  {
    'id': 'm1',
    'conversationId': 'cv1',
    'direction': 'IN',
    'author': 'CUSTOMER',
    'staff': null,
    'text': 'молоко 2, хлеб',
    'attachments': [],
    'meta': null,
    'createdAt': '2026-12-05T09:30:00Z',
  },
  {
    'id': 'm2',
    'conversationId': 'cv1',
    'direction': 'OUT',
    'author': 'STAFF',
    'staff': {'id': 's1', 'name': 'Мадина'},
    'text': 'Собираем ваш заказ',
    'attachments': [],
    'meta': null,
    'createdAt': '2026-12-05T09:31:00Z',
  },
  {
    'id': 'm3',
    'conversationId': 'cv1',
    'direction': 'OUT',
    'author': 'BOT',
    'staff': null,
    'text': null,
    'attachments': [],
    'meta': {'kind': 'selection', 'orderId': 'o1', 'token': 'tok123', 'total': 45.5, 'count': 3},
    'createdAt': '2026-12-05T09:40:00Z',
  },
];

Map<String, dynamic> _inlineSelectionJson({
  String status = 'AWAITING_CLIENT',
  double qty1 = 2,
  bool item2Removed = false,
}) {
  final i1Total = 15.0 * qty1;
  final i2Total = item2Removed ? 0.0 : 5.0;
  final itemsTotal = i1Total + i2Total;
  const deliveryFee = 10.0;
  return {
    'id': 'o1',
    'number': 1042,
    'token': 'tok123',
    'status': status,
    'courierStage': 'NONE',
    'channel': 'ANDROID',
    'source': 'LIST',
    'lang': 'ru',
    'items': [
      {
        'id': 'i1',
        'productId': 'p1',
        'name': 'Молоко 1 л',
        'price': 15.0,
        'quantity': qty1,
        'unit': 'PCS',
        'isWeighted': false,
        'lineTotal': i1Total,
        'status': 'FOUND',
      },
      {
        'id': 'i2',
        'productId': 'p2',
        'name': 'Хлеб',
        'price': 5.0,
        'quantity': 1,
        'unit': 'PCS',
        'isWeighted': false,
        'lineTotal': 5.0,
        'status': item2Removed ? 'REMOVED' : 'FOUND',
      },
    ],
    'notFound': [],
    'itemsTotal': itemsTotal,
    'deliveryFee': deliveryFee,
    'needsTruck': false,
    'truckFee': null,
    'total': itemsTotal + deliveryFee,
    'hasWeighted': false,
    'weightPending': false,
    'address': 'Рудаки 10, кв 5',
    'phone': '992901234567',
    'can': {'confirm': status == 'AWAITING_CLIENT', 'cancel': true, 'repeat': true},
    'isOwner': true,
    'savedAddresses': [
      {'id': 'a1', 'text': 'Рудаки 10, кв 5', 'isDefault': true},
      {'id': 'a2', 'text': 'Сомони 25, офис 3', 'isDefault': false},
    ],
  };
}

class _FakeInlineListsRepo extends ListsRepo {
  _FakeInlineListsRepo(super.api);

  double qty1 = 2;
  bool item2Removed = false;
  String status = 'AWAITING_CLIENT';
  String? confirmedAddressId;
  String? confirmedAddress;
  String? confirmedPhone;
  int confirmCalls = 0;

  OrderView _view() => OrderView.fromJson(_inlineSelectionJson(status: status, qty1: qty1, item2Removed: item2Removed));

  @override
  Future<OrderView> selection(String token) async => _view();

  @override
  Future<OrderView> setItemQty(String token, String itemId, double quantity) async {
    if (itemId == 'i1') qty1 = quantity;
    return _view();
  }

  @override
  Future<OrderView> removeItem(String token, String itemId) async {
    if (itemId == 'i2') item2Removed = true;
    return _view();
  }

  @override
  Future<OrderView> restoreItem(String token, String itemId) async {
    if (itemId == 'i2') item2Removed = false;
    return _view();
  }

  @override
  Future<OrderView> confirmSelection(
    String token, {
    String? name,
    String? addressId,
    String? address,
    String? landmark,
    String? phone,
    String? phone2,
    String? comment,
  }) async {
    confirmCalls++;
    confirmedAddressId = addressId;
    confirmedAddress = address;
    confirmedPhone = phone;
    status = 'CONFIRMED';
    return _view();
  }
}

class _TrackingChatRepo extends FakeChatRepo {
  _TrackingChatRepo(super.store, super.state);

  String? startedName;
  String? startedPhone;
  AddressInput? startedAddress;
  String? sentVoicePath;
  int? sentVoiceDuration;
  int repeatLastCalls = 0;

  @override
  Future<ChatState> start({String? name, String? phone, AddressInput? address}) async {
    startedName = name;
    startedPhone = phone;
    startedAddress = address;
    state = ChatState(
      started: true,
      needsOnboarding: false,
      conversationId: 'cv1',
      name: name,
      phone: phone,
      messages: state.messages,
      work: state.work,
    );
    return state;
  }

  @override
  Future<ChatSendResult> send({
    String? text,
    bool asList = false,
    List<String> photos = const [],
    String? voicePath,
    int? voiceDuration,
  }) async {
    sentVoicePath = voicePath;
    sentVoiceDuration = voiceDuration;
    return const ChatSendResult(kind: 'message', messages: []);
  }

  @override
  Future<OrderView> repeatLast() async {
    repeatLastCalls++;
    return OrderView.fromJson(_inlineSelectionJson(status: 'LIST_RECEIVED'));
  }
}

class _TrackingProfileRepo extends FakeProfileRepo {
  _TrackingProfileRepo(super.store);

  final List<String> addedAddresses = [];

  @override
  Future<CustomerProfile> addAddress(
    String? text, {
    String? label,
    String? landmark,
    double? lat,
    double? lng,
    bool? isDefault,
  }) async {
    final t = text ?? '';
    addedAddresses.add(t);
    final cur = store.profile ??
        const CustomerProfile(
          id: 'g1',
          name: null,
          phone: null,
          phoneFormatted: '',
          isGuest: true,
          lang: 'ru',
          notifyStatus: true,
          notifyPromos: true,
          addresses: [],
        );
    final next = CustomerProfile(
      id: cur.id,
      name: cur.name,
      phone: cur.phone,
      phoneFormatted: cur.phoneFormatted,
      isGuest: cur.isGuest,
      lang: cur.lang,
      notifyStatus: cur.notifyStatus,
      notifyPromos: cur.notifyPromos,
      addresses: [
        ...cur.addresses,
        Address(id: 'a_new', label: label, text: t, landmark: landmark, lat: lat, lng: lng, isDefault: isDefault ?? true),
      ],
    );
    await store.setProfile(next);
    return next;
  }
}

void main() {
  testWidgets('ChatBubble renders mine/staff/bot and selection card from JSON', (tester) async {
    useNarrowPhone(tester, height: 800);
    final env = await TestEnv.create();
    final messages = _messagesJson.map(ChatMessage.fromJson).toList();
    String? opened;
    await tester.pumpWidget(env.app(Scaffold(
      body: ListView(
        children: [
          for (final m in messages) ChatBubble(message: m, onOpenSelection: (t) => opened = t),
        ],
      ),
    )));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('молоко 2, хлеб'), findsOneWidget);
    expect(find.text('14:30'), findsOneWidget); // Душанбе UTC+5
    expect(find.text('Мадина'), findsOneWidget);
    expect(find.text('Собираем ваш заказ'), findsOneWidget);
    expect(find.text('Ердамчй'), findsOneWidget); // подпись бота
    expect(find.text('Товары готовы — проверьте'), findsOneWidget);
    expect(find.text('3 товара на 45,50 сом.'), findsOneWidget);
    await tester.tap(find.text('Открыть и оформить'));
    expect(opened, 'tok123');
  });

  test('mergeChatMessages dedupes by id and sorts by createdAt', () {
    final all = _messagesJson.map(ChatMessage.fromJson).toList();
    final merged = mergeChatMessages([all[2], all[0]], [all[1], all[0]]);
    expect(merged.map((m) => m.id), ['m1', 'm2', 'm3']);
  });

  test('mergeChatMessages orders customer message before autoreply on equal createdAt', () {
    final autoreply = ChatMessage.fromJson({
      'id': 'm_auto',
      'conversationId': 'cv1',
      'direction': 'OUT',
      'author': 'SYSTEM',
      'text': 'Список принят!',
      'createdAt': '2026-12-18T07:39:00.000Z',
    });
    final mine = ChatMessage.fromJson({
      'id': 'm_user',
      'conversationId': 'cv1',
      'direction': 'IN',
      'author': 'CUSTOMER',
      'text': 'Груши — 2',
      'createdAt': '2026-12-18T07:39:00.000Z',
    });
    // Даже если автоответ пришёл по сокету раньше, чем HTTP вернул сообщение клиента.
    final merged = mergeChatMessages([autoreply], [mine]);
    expect(merged.map((m) => m.id), ['m_user', 'm_auto']);
  });

  testWidgets('ChatScreen started: feed, off-hours banner, quick pills, composer', (tester) async {
    useNarrowPhone(tester, height: 800);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true);
    final state = ChatState.fromJson({
      'started': true,
      'conversationId': 'cv1',
      'messages': _messagesJson,
      'work': {'isOpen': false, 'opensAt': '09:00', 'opensDay': 'tomorrow'},
    });
    final listsRepo = _FakeInlineListsRepo(ApiClient(env.store));
    final lastOrder = OrderListItem.fromJson({
      'id': 'o_prev',
      'number': 99,
      'status': 'DELIVERED',
      'total': 50.0,
      'itemsCount': 2,
      'summary': 'Молоко, хлеб',
      'preview': [],
      'canRepeat': true,
    });
    await tester.pumpWidget(env.app(
      const ChatScreen(isRootTab: true),
      overrides: [
        chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, state)),
        listsRepoProvider.overrideWithValue(listsRepo),
        lastOrderProvider.overrideWith((ref) async => lastOrder),
        chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
        orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty()),
      ],
    ));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Чат с оператором'), findsOneWidget);
    expect(find.text('ответим завтра с 09:00'), findsOneWidget);
    expect(find.textContaining('Сейчас нерабочее время'), findsOneWidget);
    expect(find.text('Заказ №1042'), findsOneWidget);
    expect(find.text('Это список покупок'), findsNothing);
    expect(find.text('Написать список'), findsOneWidget);
    expect(find.text('Например: молоко 2, хлеб'), findsOneWidget);
    expect(find.text('Повторить прошлый заказ'), findsOneWidget);
    expect(find.byTooltip('Прикрепить фото'), findsOneWidget);
  });

  testWidgets('ChatScreen not started: list first, then contact sheet asks phone, address, landmark, name and saves them', (tester) async {
    useNarrowPhone(tester, height: 1000);
    final env = await TestEnv.create();
    final state = ChatState.fromJson({'started': false, 'messages': [], 'work': {'isOpen': true}});
    final chatRepo = _TrackingChatRepo(env.store, state);
    final profileRepo = _TrackingProfileRepo(env.store);
    final listsRepo = _StartListsRepo(ApiClient(env.store));

    await tester.pumpWidget(env.app(
      const ChatScreen(isRootTab: true),
      profileRepo: profileRepo,
      overrides: [
        chatRepoProvider.overrideWithValue(chatRepo),
        listsRepoProvider.overrideWithValue(listsRepo),
        chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
      ],
    ));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Что вам привезти?'), findsOneWidget);
    expect(find.text('Отправить'), findsOneWidget);
    expect(find.text('Как это работает'), findsOneWidget);
    expect(find.text('Оператор на связи'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('list-note-text')), 'молоко 2\nхлеб');
    await tester.tap(find.byKey(const ValueKey('list-note-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Куда привезти?'), findsOneWidget);
    expect(find.text('Телефон'), findsOneWidget);
    expect(find.text('Адрес'), findsOneWidget);
    expect(find.text('Ориентир'), findsOneWidget);
    expect(find.text('Имя'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('contact-phone')), '901234567');
    await tester.enterText(find.byKey(const ValueKey('addr-text')), 'ул. Рудаки 10, кв 5');
    await tester.enterText(find.byKey(const ValueKey('addr-landmark')), 'возле парка');
    await tester.enterText(find.byKey(const ValueKey('contact-name')), 'Фарход');
    await tester.ensureVisible(find.byKey(const ValueKey('contact-submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('contact-submit')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(listsRepo.sentText, 'молоко 2\nхлеб');
    expect(listsRepo.sentName, 'Фарход');
    expect(listsRepo.sentPhone, '+992 90 123 45 67');
    expect(listsRepo.sentAddress, 'ул. Рудаки 10, кв 5');
    expect(listsRepo.sentLandmark, 'возле парка');
    expect(env.prefs.getString('ydm.delivery.address'), 'ул. Рудаки 10, кв 5');
    expect(env.prefs.getString('ydm.delivery.landmark'), 'возле парка');
  });

  testWidgets('InlineSelectionCard in chat: qty edit, address switch, edit focus, 1-tap approve at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 1100);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    final state = ChatState.fromJson({
      'started': true,
      'conversationId': 'cv1',
      'messages': [_messagesJson[2]],
      'work': {'isOpen': true},
    });
    final listsRepo = _FakeInlineListsRepo(ApiClient(env.store));

    await tester.pumpWidget(env.app(
      const ChatScreen(isRootTab: true),
      overrides: [
        chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, state)),
        listsRepoProvider.overrideWithValue(listsRepo),
        lastOrderProvider.overrideWith((ref) async => null),
        chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
        orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty()),
      ],
    ));
    await tester.pumpAndSettle();

    // Без переполнений на 360 px в таджикском.
    expect(tester.takeException(), isNull);
    expect(find.text('Молоко 1 л'), findsOneWidget);
    expect(find.text('Хлеб'), findsOneWidget);
    expect(find.text('Сомони 25, офис 3'), findsOneWidget);

    // Меняем количество первой позиции (2 → 3): итог пересчитывается сразу (45 -> 60).
    expect(find.text(money(45, 'tg')), findsOneWidget);
    final plusButtons = find.byIcon(LucideIcons.plus);
    await tester.tap(plusButtons.first);
    await tester.pumpAndSettle();
    expect(listsRepo.qty1, 3);
    expect(find.text(money(60, 'tg')), findsOneWidget);

    // Переключаем сохранённый адрес на второй.
    await tester.tap(find.text('Сомони 25, офис 3'));
    await tester.pumpAndSettle();

    // Кнопка «Изменить» фокусирует поле ввода и меняет подсказку.
    await tester.tap(find.byKey(const ValueKey('chat-sel-edit')));
    await tester.pumpAndSettle();
    expect(find.text('Нависед, чиро иваз ё хориҷ кунем…'), findsOneWidget);

    // Кнопка «Одобрить» подтверждает в 1 тап на выбранный сохранённый адрес.
    await tester.tap(find.byKey(const ValueKey('chat-sel-approve')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(listsRepo.confirmCalls, 1);
    expect(listsRepo.confirmedAddressId, 'a2');
    expect(listsRepo.confirmedPhone, '+992 90 123 45 67');
    expect(find.byKey(const ValueKey('chat-sel-approve')), findsNothing);
    expect(find.text('Фармоиши №1042'), findsOneWidget);
    expect(find.text('Шумо фармоишро тасдиқ кардед. Вақте ки курйер мебарояд, хабар медиҳем.'), findsOneWidget);
    expect(find.text('Кушодани фармоиш'), findsOneWidget);
  });

  testWidgets('ChatScreen live socket message is merged into the feed', (tester) async {
    useNarrowPhone(tester, height: 800);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true);
    final state = ChatState.fromJson({'started': true, 'messages': [_messagesJson[0]], 'work': {'isOpen': true}});
    final live = StreamControllerHolder();
    await tester.pumpWidget(env.app(
      const ChatScreen(),
      overrides: [
        chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, state)),
        lastOrderProvider.overrideWith((ref) async => null),
        chatMessageStreamProvider.overrideWith((ref) => live.stream),
      ],
    ));
    await tester.pumpAndSettle();
    expect(find.text('Собираем ваш заказ'), findsNothing);

    live.add(ChatMessage.fromJson(_messagesJson[1]));
    await tester.pumpAndSettle();
    expect(find.text('Собираем ваш заказ'), findsOneWidget);
    await live.close();
  });

  test('DeliveryPrefs saves and clears values in SharedPreferences', () async {
    final env = await TestEnv.create();
    final container = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(env.prefs)]);
    addTearDown(container.dispose);

    await container.read(deliveryPrefsProvider.notifier).save(address: 'Рудаки 10', landmark: 'парк');
    expect(container.read(deliveryPrefsProvider).address, 'Рудаки 10');
    expect(container.read(deliveryPrefsProvider).landmark, 'парк');

    await container.read(deliveryPrefsProvider.notifier).clear();
    expect(container.read(deliveryPrefsProvider).address, isNull);
    expect(container.read(deliveryPrefsProvider).landmark, isNull);
  });
}

/// Простой контроллер потока для теста реалтайма.
class StreamControllerHolder {
  final _c = StreamController<ChatMessage>.broadcast();

  Stream<ChatMessage> get stream => _c.stream;

  void add(ChatMessage m) => _c.add(m);

  Future<void> close() => _c.close();
}

class _StartListsRepo extends ListsRepo {
  _StartListsRepo(super.api);

  String? sentText;
  String? sentName;
  String? sentPhone;
  String? sentAddress;
  String? sentLandmark;

  @override
  Future<OrderView> sendList({
    String? text,
    String? comment,
    List<String> photos = const [],
    String? name,
    String? phone,
    String? addressId,
    String? address,
    String? landmark,
    double? lat,
    double? lng,
  }) async {
    sentText = text;
    sentName = name;
    sentPhone = phone;
    sentAddress = address;
    sentLandmark = landmark;
    return OrderView.fromJson({
      'id': 'o_start',
      'number': 10,
      'token': 'tok_start',
      'status': 'LIST_RECEIVED',
      'channel': 'ANDROID',
      'source': 'LIST',
      'lang': 'ru',
      'itemsTotal': 0,
      'deliveryFee': 0,
      'total': 0,
      'hasWeighted': false,
      'weightPending': false,
    });
  }
}
