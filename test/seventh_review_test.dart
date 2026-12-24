import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/realtime/live_refresh.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/cart/cart_controller.dart';
import 'package:yordamchi/features/cart/cart_screen.dart';
import 'package:yordamchi/features/chat/cancel_intent.dart';
import 'package:yordamchi/features/chat/chat_screen.dart';
import 'package:yordamchi/features/home/contact_sheet.dart';
import 'package:yordamchi/features/orders/addition_sheet.dart';
import 'package:yordamchi/features/orders/delivery_time.dart';
import 'package:yordamchi/features/orders/extra_card.dart';
import 'package:yordamchi/features/orders/order_screen.dart';
import 'package:yordamchi/features/orders/orders_providers.dart';
import 'package:yordamchi/features/selection/selection_screen.dart';

import 'account_test_utils.dart';

/// Проверки сайта с 5-й по 7-ю (ТЗ 23–24.12.2026) — те же решения в приложении.
class _Repo extends ListsRepo {
  _Repo(super.api, {this.view, this.open, this.list = const [], this.extraAnswer});

  OrderView? view;
  OpenOrder? open;
  final List<OrderListItem> list;
  final OrderView Function()? extraAnswer;
  final List<String> calls = [];
  Map<String, Object?>? confirmed;

  @override
  Future<OpenOrder?> openOrder() async => open;

  @override
  Future<OrderView> order(String id) async => view!;

  @override
  Future<OrderView> selection(String token) async => view!;

  @override
  Future<OrderListPage> orders({int page = 1}) async => OrderListPage(items: list, total: list.length, page: 1, pages: 1);

  @override
  Future<OrderView> cancelOrder(String id, {String? reason}) async {
    calls.add('cancel:$id');
    return _order('CANCELLED', extra: {'cancelledByClient': true});
  }

  @override
  Future<OrderView> cancelSelection(String token, {String? reason}) async {
    calls.add('cancelSelection:$token');
    return _order('CANCELLED', extra: {'cancelledByClient': true});
  }

  @override
  Future<OrderView> answerExtra(String token, {required bool confirm, required double total}) async {
    calls.add('extra:$confirm:$total');
    return extraAnswer!();
  }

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
    String? addToOrderId,
    String? repeatOfId,
    bool newOrder = false,
    String? voicePath,
    int? voiceDuration,
  }) async {
    calls.add('list:$text:$addToOrderId');
    return _order('PICKING');
  }

  @override
  Future<OrderView> orderFromCart(
    List<CartItemInput> items, {
    String? name,
    String? phone,
    String? addressId,
    String? address,
    String? landmark,
    double? lat,
    double? lng,
    String? comment,
    String? addToOrderId,
    bool newOrder = false,
  }) async {
    calls.add('cart:${items.length}:$addToOrderId:$newOrder');
    return _order(addToOrderId != null ? 'AWAITING_CLIENT' : 'PICKING');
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
    double? lat,
    double? lng,
  }) async {
    confirmed = {'addressId': addressId, 'address': address, 'landmark': landmark, 'lat': lat, 'lng': lng};
    return view = _order('CONFIRMED');
  }
}

class _ChatRepo extends FakeChatRepo {
  _ChatRepo(super.store, super.state, {this.list = false});

  /// Что отвечает `/chat/kind`.
  final bool list;
  final List<String> calls = [];
  int gets = 0;
  Completer<void>? hold;

  @override
  Future<ChatState> get() async {
    gets++;
    final answer = state;
    await hold?.future;
    return answer;
  }

  @override
  Future<bool> isList(String text) async {
    calls.add('kind');
    return list;
  }

  @override
  Future<ChatState> start({String? name, String? phone, AddressInput? address}) async {
    calls.add('start:$name:${address?.text}');
    return state = state.copyWith(started: true, name: name, phone: phone);
  }

  @override
  Future<ChatSendResult> send({String? text, bool asList = false, List<String> photos = const [], String? voicePath, int? voiceDuration}) async {
    calls.add('send:$text:$asList');
    return const ChatSendResult(kind: 'message');
  }
}

class _Cart extends CartController {
  @override
  List<CartLine> build() => [
    CartLine(product: Product.fromJson({'id': 'p1', 'slug': 'p1', 'name': 'Хлеб', 'price': 5, 'unit': 'PCS', 'inStock': true, 'isActive': true}), quantity: 1),
  ];

  @override
  Future<int> refreshPrices() async => 0;
}

const _item = {'id': 'i1', 'position': 0, 'name': 'Молоко', 'productId': 'p', 'unit': 'PCS', 'price': 14, 'quantity': 2, 'lineTotal': 28, 'status': 'FOUND'};

OrderView _order(String status, {Map<String, dynamic> extra = const {}}) => OrderView.fromJson({
  'id': 'o1',
  'number': 77,
  'token': 'tok',
  'status': status,
  'channel': 'ANDROID',
  'source': 'LIST',
  'lang': 'tg',
  'items': [_item],
  'itemsTotal': 50,
  'deliveryFee': 10,
  'total': 60,
  'isOwner': true,
  'can': {'confirm': true, 'cancel': true},
  ...extra,
});

OrderListItem _row(String id, int number, String status, {Map<String, dynamic> extra = const {}}) => OrderListItem.fromJson({
  'id': id, 'number': number, 'status': status, 'channel': 'IOS', 'total': 60, 'itemsCount': 1, 'title': 'Шир', 'canRepeat': false, ...extra,
});

ChatMessage _msg(String id, {bool mine = false, String author = 'BOT', String? text, String? orderId, Map<String, dynamic>? meta}) => ChatMessage.fromJson({
  'id': id,
  'conversationId': 'cv',
  'direction': mine ? 'IN' : 'OUT',
  'author': mine ? 'CUSTOMER' : author,
  'text': text ?? 'текст $id',
  'orderId': orderId,
  'meta': meta,
  'createdAt': DateTime.utc(2026, 12, 24, 5, int.parse(id.substring(1))).toIso8601String(),
});

final _sentExtra = {
  'state': 'sent',
  'sentAt': '2026-12-24T05:30:00.000Z',
  'items': [
    {..._item, 'id': 'x1', 'name': 'Хлеб белый', 'price': 5, 'lineTotal': 10},
  ],
  'rest': [
    {'id': 'x2', 'position': 1, 'sourceLine': 'жираф', 'status': 'NOT_FOUND'},
  ],
  'added': 10,
  'total': 70,
};

final _noOrderEvents = orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty());
final _noChatEvents = chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty());

void main() {
  test('wantsCancel: the same examples as on the server', () {
    const yes = [
      'отмените', 'Отмените!', 'отмена', 'Отмена заказа', 'не надо', 'Не надо.', 'уже не надо, спасибо', 'не нужно', 'Заказ не нужен',
      'бекор кунед', 'Бекор кунед, лутфан', 'фармоишро бекор кунед', 'даркор нест', 'отмените пожалуйста заказ', 'Отмените заказ №1201',
      'здравствуйте, хочу отменить заказ', 'Отмените заказ, я уехал в другой город', 'я передумал, отмените', 'otmena', 'bekor kuned',
      'отмените, не надо', 'бекор кунед, даркор нест', 'заказ больше не нужен', 'больше не надо, отмените', 'как отменить заказ?',
      'можно отменить заказ?', 'фармоиш дигар даркор нест', 'мехоҳам фармоишро бекор кунам',
    ];
    const no = [
      '', null, 'лук не надо', 'не надо звонить', 'не надо пакет', 'не отменяйте', 'не надо отменять', 'не нужно пока отменять заказ',
      'бекор накунед', 'отмените лук', 'отмените в заказе лук', 'пиёз даркор нест', 'отменный хлеб', 'отменно, спасибо', 'когда привезёте?',
      'молоко 2, хлеб', 'мне не надо сдачи', 'больше ничего не надо', 'Всё, больше ничего не нужно, спасибо', 'спасибо, больше не надо',
      'Дигар даркор нест, рахмат', 'сейчас не надо', 'пока не нужно', 'мне не нужно срочно', 'заказ не нужно срочно', 'отменять заказ не надо',
      'заказ отменять не буду', 'отмена не нужна', 'фармоишро бекор кардан даркор нест', 'заказ бекор нашавад', 'почему вы отменили мой заказ?',
      'заказ отменён?', 'чаро фармоишро бекор кардед?', 'если нет молока, отмените заказ',
    ];
    for (final t in yes) {
      expect(wantsCancel(t), isTrue, reason: t);
    }
    for (final t in no) {
      expect(wantsCancel(t), isFalse, reason: '$t');
    }
  });

  test('delivery time: counted from now until confirmed, late afterwards, silent before and after', () {
    final now = DateTime.utc(2026, 12, 24, 12, 2);
    DeliveryPlan plan(String status, {String? at, int? inMin}) => DeliveryPlan.fromJson({'status': status, 'deliverAt': at, 'deliverInMin': inMin})!;
    expect(plan('AWAITING_CLIENT', inMin: 60).eta(now)!.at!.toUtc(), DateTime.utc(2026, 12, 24, 13, 5)); // вверх до 5 минут
    expect(plan('AWAITING_CLIENT', at: '2026-12-24T12:00:00Z').eta(now), (at: null, late: false)); // прошедшее не обещаем
    expect(plan('ASSEMBLING', at: '2026-12-24T12:00:00Z').eta(now), (at: null, late: true));
    expect(plan('CONFIRMED').eta(now), (at: null, late: false));
    expect(plan('PICKING', inMin: 60).eta(now), isNull);
    expect(plan('DELIVERED', at: '2026-12-24T12:00:00Z').eta(now), isNull);
    expect(DeliveryPlan.fromJson({'status': 'CONFIRMED'}), isNull); // старый API
  });

  test('chat: cancelled orders and the unanswered question', () {
    final cancel = _msg('m2', meta: {'kind': 'status', 'status': 'CANCELLED', 'orderId': 'o1'});
    final back = _msg('m3', meta: {'kind': 'selection', 'token': 't', 'orderId': 'o1'});
    expect(cancelledOrders([cancel]), {'o1'});
    expect(cancelledOrders([cancel, back]), isEmpty);
    final question = _msg('m4', mine: true);
    expect(unansweredIndex([back, question]), 1);
    expect(unansweredIndex([question, _msg('m5', author: 'STAFF')]), -1);
    expect(unansweredIndex([_msg('m4', mine: true, orderId: 'o1')]), -1);
  });

  test('home orders: a new sum waits for the client like an unconfirmed order', () {
    final rows = [_row('a', 3, 'PICKING'), _row('b', 2, 'WITH_COURIER'), _row('c', 1, 'ASSEMBLING', extra: {'extra': 'sent'})];
    expect(activeOrdersByUrgency(rows).map((o) => o.id), ['c', 'b', 'a']);
  });

  testWidgets('Addition sheet names the state of the order and the price of one more delivery (320px, tg)', (tester) async {
    tester.view.physicalSize = const Size(640, 1400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final env = await TestEnv.create(lang: 'tg');
    AdditionChoice? choice;
    Future<void> open(String mode) async {
      final order = OpenOrder.fromJson({'id': 'o1', 'number': 9, 'token': 't', 'mode': mode, 'fee': 15});
      await tester.pumpWidget(
        env.app(Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () async => choice = await showAdditionSheet(c, order), child: const Text('open'))))),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await open('assembling');
    expect(find.text('Фармоиши №9-ро аллакай ҷамъ мекунем'), findsOneWidget);
    await tester.tap(find.textContaining('Фармоиши нав, боз 15'));
    await tester.pumpAndSettle();
    expect(choice, AdditionChoice.newOrder);

    await open('courier');
    expect(find.text('Курйер аллакай дар роҳ аст'), findsOneWidget);
    expect(find.byKey(const ValueKey('addition-add')), findsNothing);
    expect(find.text('Фармоиши нав додан'), findsOneWidget);
    await tester.tap(find.text('Бекор'));
    await tester.pumpAndSettle();
    expect(choice, isNull);
  });

  testWidgets('Cart: goods go to the open order and the client checks it at once', (tester) async {
    useNarrowPhone(tester, height: 1600);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true);
    final repo = _Repo(ApiClient(env.store), open: OpenOrder.fromJson({'id': 'o7', 'number': 7, 'token': 't7', 'mode': 'awaiting', 'fee': 15}));
    await tester.pumpWidget(
      env.app(
        const SizedBox(),
        router: GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const CartScreen()),
            GoRoute(path: '/orders/:id', builder: (_, _) => const Scaffold(body: Text('order'))),
            GoRoute(path: '/s/:token', builder: (_, s) => Scaffold(body: Text('check-${s.pathParameters['token']}'))),
          ],
        ),
        overrides: [
          listsRepoProvider.overrideWithValue(repo),
          chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, const ChatState(started: true))),
          sectionsProvider.overrideWith((ref) async => const []),
          cartProvider.overrideWith(_Cart.new),
          _noOrderEvents,
          _noChatEvents,
        ],
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(CartScreen)));
    await tester.ensureVisible(find.text('Оформить заказ'));
    await tester.tap(find.text('Оформить заказ'));
    await tester.pumpAndSettle();
    expect(find.text('Заказ №7 ждёт вашего подтверждения'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('addition-add')));
    await tester.pumpAndSettle();
    expect(repo.calls, ['cart:1:o7:false']);
    expect(find.text('check-tok'), findsOneWidget);
    expect(container.read(cartProvider), isEmpty);
  });

  group('Chat screen', () {
    Future<(TestEnv, _Repo, _ChatRepo)> open(
      WidgetTester tester, {
      List<ChatMessage> messages = const [],
      OpenOrder? openOrder,
      List<OrderListItem> orders = const [],
      bool list = false,
      bool known = true,
      Stream<ChatMessage>? live,
      Completer<void>? hold,
    }) async {
      useNarrowPhone(tester, height: 900);
      final env = await TestEnv.create(profile: known ? CustomerProfile.fromJson(sampleCustomer) : null, session: true, lang: 'tg');
      final repo = _Repo(ApiClient(env.store), open: openOrder, list: orders);
      final chat = _ChatRepo(env.store, ChatState(started: true, messages: messages, work: const WorkStatus(isOpen: true), deliveryFee: 15), list: list)..hold = hold;
      await tester.pumpWidget(
        env.app(
          const ChatScreen(isRootTab: true),
          overrides: [
            listsRepoProvider.overrideWithValue(repo),
            chatRepoProvider.overrideWithValue(chat),
            _noOrderEvents,
            if (live == null) _noChatEvents else chatMessageStreamProvider.overrideWith((ref) => live),
          ],
        ),
      );
      await tester.pumpAndSettle();
      return (env, repo, chat);
    }

    Future<void> say(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField).first, text);
      await tester.pump();
      await tester.tap(find.byTooltip('Фиристодан'));
      // под шторкой крутится индикатор отправки — ждём по времени
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
      expect(tester.takeException(), isNull);
    }

    testWidgets('goods with an open order: asks first, "add" keeps one delivery', (tester) async {
      final order = OpenOrder.fromJson({'id': 'o7', 'number': 7, 'token': 't', 'mode': 'picking', 'fee': 15});
      final (_, repo, chat) = await open(tester, openOrder: order, list: true);
      await say(tester, 'боз нон 2');
      expect(repo.calls, isEmpty);
      await tester.tap(find.text('Илова ба фармоиши №7'));
      await tester.pumpAndSettle();
      expect(repo.calls, ['list:боз нон 2:o7']);
      expect(chat.calls, ['kind']); // второй заказ не создан
    });

    testWidgets('a question goes to the operator without questions', (tester) async {
      final order = OpenOrder.fromJson({'id': 'o7', 'number': 7, 'token': 't', 'mode': 'picking', 'fee': 15});
      final (_, _, chat) = await open(tester, openOrder: order);
      await say(tester, 'кай меоред?');
      expect(chat.calls, ['kind', 'send:кай меоред?:false']);
    });

    testWidgets('a new client with a list is asked for the address, with a question — only for contacts', (tester) async {
      final (_, _, chat) = await open(tester, known: false, list: true);
      await say(tester, 'шир 2');
      expect(find.text('Ба куҷо биёрем?'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('contact-phone')), '901234567');
      await tester.enterText(find.byKey(const ValueKey('contact-name')), 'Али');
      await tester.enterText(find.byKey(const ValueKey('addr-text')), 'Рӯдакӣ 10');
      await tester.tap(find.byKey(const ValueKey('contact-submit')));
      await tester.pumpAndSettle();
      expect(chat.calls, ['kind', 'start:Али:Рӯдакӣ 10', 'send:шир 2:true']);
    });

    testWidgets('"cancel it" offers a button for every order that can still be cancelled', (tester) async {
      final (_, repo, _) = await open(
        tester,
        messages: [_msg('m1', mine: true, text: 'бекор кунед')],
        orders: [_row('o1', 5, 'PICKING'), _row('o2', 4, 'WITH_COURIER'), _row('o3', 3, 'DELIVERED')],
      );
      expect(find.byKey(const ValueKey('chat-handed')), findsOneWidget);
      expect(find.text('Бекор кардани фармоиши №4'), findsNothing);
      await tester.tap(find.text('Бекор кардани фармоиши №5'));
      await tester.pumpAndSettle();
      expect(repo.calls, isEmpty); // сначала спрашиваем
      await tester.tap(find.text('Ҳа, бекор кардан'));
      await tester.pumpAndSettle();
      expect(repo.calls, ['cancel:o1']);
    });

    testWidgets('a cancelled order: a line about it, earlier promises are gone', (tester) async {
      await open(tester, messages: [
        _msg('m1', text: 'Дар 15 дақиқа ҷавоб медиҳем', meta: {'kind': 'autoreply', 'event': 'accepted', 'orderId': 'o1', 'number': 5}),
        _msg('m2', meta: {'kind': 'status', 'status': 'CANCELLED', 'byClient': true, 'orderId': 'o1', 'number': 5}),
      ]);
      expect(find.text('Шумо фармоиши №5-ро бекор кардед'), findsOneWidget);
      expect(find.textContaining('15 дақиқа'), findsNothing);
      expect(find.text('Рӯйхати №5 қабул шуд'), findsOneWidget);
    });

    testWidgets('refreshes itself, and an older answer does not erase a newer live message', (tester) async {
      final live = StreamController<ChatMessage>.broadcast();
      addTearDown(live.close);
      final (_, _, chat) = await open(tester, messages: [_msg('m1')], live: live.stream);
      final before = chat.gets;
      chat.hold = Completer<void>();
      await tester.pump(kLiveRefreshEvery);
      expect(chat.gets, before + 1);
      live.add(_msg('m2', author: 'STAFF', text: 'живое'));
      await tester.pump();
      chat.hold!.complete();
      await tester.pumpAndSettle();
      expect(find.text('живое'), findsOneWidget);
    });
  });

  testWidgets('Extra goods: new sum, answer, gone goods are explained (320px, tg)', (tester) async {
    tester.view.physicalSize = const Size(640, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final env = await TestEnv.create(session: true, lang: 'tg');
    var order = _order('ASSEMBLING', extra: {'extra': _sentExtra});
    late _Repo repo;
    Future<void> open(OrderView Function() answer) async {
      repo = _Repo(ApiClient(env.store), extraAnswer: answer);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        env.app(
          Scaffold(
            body: StatefulBuilder(
              builder: (_, set) => SingleChildScrollView(
                child: order.extra == null ? const Text('done') : ExtraCard(order: order, onChanged: (d) => set(() => order = d)),
              ),
            ),
          ),
          overrides: [listsRepoProvider.overrideWithValue(repo)],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await open(() => _order('ASSEMBLING'));
    expect(find.text('Наёфтем: жираф'), findsOneWidget);
    expect(find.byKey(const ValueKey('extra-total')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('extra-yes')));
    await tester.pumpAndSettle();
    expect(repo.calls, ['extra:true:70.0']);
    expect(find.text('done'), findsOneWidget);

    order = _order('ASSEMBLING', extra: {'extra': _sentExtra});
    await open(() => throw PricesChangedException(409, 'x', changes: const [], order: _order('ASSEMBLING')));
    await tester.tap(find.byKey(const ValueKey('extra-no')));
    await tester.pumpAndSettle();
    expect(repo.calls, ['extra:false:60.0']);
    expect(find.text('Ин молҳо дигар нестанд. Фармоиш ҳамон тавр мемонад'), findsOneWidget);
  });

  testWidgets('Order screen: promised time large, late text when it has passed', (tester) async {
    useNarrowPhone(tester, height: 1500);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    Future<void> open(DateTime at) async {
      await tester.pumpWidget(const SizedBox());
      final view = _order('WITH_COURIER', extra: {'deliverAt': at.toUtc().toIso8601String(), 'deliverInMin': null});
      await tester.pumpWidget(
        env.app(const OrderScreen(id: 'o1'), overrides: [listsRepoProvider.overrideWithValue(_Repo(ApiClient(env.store), view: view)), _noOrderEvents]),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await open(DateTime.now().add(const Duration(days: 3)));
    expect(find.descendant(of: find.byType(DeliveryTimeView), matching: find.textContaining('меорем')), findsOneWidget);
    await open(DateTime.now().subtract(const Duration(minutes: 1)));
    expect(find.text('Каме дер мекунем, оператор вақти навро мегӯяд'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Pickup: the word instead of the delivery price, no truck row (360px, ru and tg)', (tester) async {
    useNarrowPhone(tester, height: 1500);
    for (final (lang, word) in [('ru', 'Самовывоз'), ('tg', 'Мизоҷ худаш гирифт')]) {
      final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: lang);
      Future<void> open(bool pickup) async {
        await tester.pumpWidget(const SizedBox());
        final view = _order('DELIVERED', extra: {
          'pickup': pickup, 'deliveryFee': pickup ? 0 : 10, 'needsTruck': true, 'truckFee': 90, 'total': pickup ? 50 : 150, 'paymentMethod': 'CASH',
        });
        await tester.pumpWidget(
          env.app(const OrderScreen(id: 'o1'), overrides: [listsRepoProvider.overrideWithValue(_Repo(ApiClient(env.store), view: view)), _noOrderEvents]),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      final truck = find.text(lang == 'ru' ? 'Грузовая доставка' : 'Расонидан бо мошини боркаш');
      await open(true);
      expect(find.text(word), findsOneWidget);
      expect(truck, findsNothing);
      await open(false);
      expect(find.text(word), findsNothing);
      expect(truck, findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox());
  });

  group('Order check', () {
    Future<_Repo> open(WidgetTester tester, OrderView view) async {
      useNarrowPhone(tester, height: 2200);
      final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true);
      final repo = _Repo(ApiClient(env.store), view: view);
      await tester.pumpWidget(
        env.app(
          const SizedBox(),
          router: GoRouter(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const SelectionScreen(token: 'tok')),
              GoRoute(path: '/orders/:id', builder: (_, _) => const Scaffold(body: Text('order'))),
            ],
          ),
          overrides: [
            listsRepoProvider.overrideWithValue(repo),
            chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, const ChatState(started: true))),
            _noOrderEvents,
            _noChatEvents,
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      return repo;
    }

    testWidgets('without goods there is nothing to confirm, only to cancel', (tester) async {
      final repo = await open(tester, _order('AWAITING_CLIENT', extra: {
        'items': [
          {..._item, 'status': 'REMOVED'},
        ],
      }));
      expect(find.byKey(const ValueKey('selection-empty')), findsOneWidget);
      expect(find.byType(CheckoutBar), findsNothing);
      await tester.tap(find.text('Отменить заказ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Да, отменить'));
      await tester.pumpAndSettle();
      expect(repo.calls, ['cancelSelection:tok']);
      expect(find.text('Заказ №77 отменён'), findsOneWidget);
    });

    testWidgets('own address of the order is sent with its point; a new text drops the point', (tester) async {
      final view = _order('AWAITING_CLIENT', extra: {'address': 'Сомони 5', 'landmark': 'аптека', 'lat': 38.5, 'lng': 68.7, 'listComment': 'не звоните', 'deliverAt': null, 'deliverInMin': 60});
      var repo = await open(tester, view);
      expect(find.byKey(const ValueKey('sel-request')), findsOneWidget);
      expect(find.byKey(const ValueKey('delivery-time')), findsWidgets);
      await tester.tap(find.text('Подтвердить'));
      await tester.pumpAndSettle();
      expect(repo.confirmed, {'addressId': null, 'address': 'Сомони 5', 'landmark': 'аптека', 'lat': 38.5, 'lng': 68.7});
      expect(find.text('order'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      repo = await open(tester, view);
      await tester.enterText(find.byKey(const ValueKey('addr-text')), 'Рудаки 1');
      await tester.pump();
      await tester.tap(find.text('Подтвердить'));
      await tester.pumpAndSettle();
      expect(repo.confirmed!['address'], 'Рудаки 1');
      expect(repo.confirmed!['lat'], isNull);
    });
  });

  testWidgets('Contact sheet: the second tap of a double tap does not close it', (tester) async {
    useNarrowPhone(tester, height: 900);
    final env = await TestEnv.create();
    await tester.pumpWidget(
      env.app(Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => showContactSheet(c, needAddress: false), child: const Text('open'))))),
    );
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.tapAt(const Offset(180, 20));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('contact-phone')), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.tapAt(const Offset(180, 20));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('contact-phone')), findsNothing);
  });
}
