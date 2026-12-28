import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/cart/cart_controller.dart';
import 'package:yordamchi/features/cart/cart_screen.dart';
import 'package:yordamchi/features/catalog/catalog_widgets.dart';
import 'package:yordamchi/features/catalog/product_pager.dart';
import 'package:yordamchi/features/catalog/section_tiles.dart';
import 'package:yordamchi/features/chat/agree_intent.dart';
import 'package:yordamchi/features/chat/chat_screen.dart';
import 'package:yordamchi/features/chat/chat_widgets.dart';
import 'package:yordamchi/features/home/item_count.dart';
import 'package:yordamchi/features/orders/orders_providers.dart';
import 'package:yordamchi/shared/widgets/widgets.dart';

import 'account_test_utils.dart';

/// 12-я проверка (28.12.2026): главные кнопки на виду, «да» — кнопка подтверждения, честные старые сообщения.
class _Lists extends ListsRepo {
  _Lists(super.api, {this.view});

  OrderView? view;
  final List<String> counted = [];
  final List<String?> confirmed = [];

  @override
  Future<({int count, bool message})> countItems(String text) async {
    counted.add(text);
    return (count: 3, message: false);
  }

  @override
  Future<OrderView> selection(String token) async => view!;

  @override
  Future<OrderView> confirmSelection(
    String token, {
    String? name,
    String? phone,
    String? phone2,
    String? addressId,
    String? address,
    String? landmark,
    double? lat,
    double? lng,
    String? comment,
  }) async {
    confirmed.add(addressId);
    return view = OrderView.fromJson(_order('CONFIRMED'));
  }
}

class _Pager extends ProductPager {
  _Pager(super.query);

  @override
  Future<PagedProducts> build() async => PagedProducts(items: const [], page: 1, pages: 1, total: query.promo == true ? 0 : 7);
}

Map<String, dynamic> _order(String status) => {
  'id': 'o1', 'number': 7, 'token': 't1', 'channel': 'IOS', 'source': 'LIST', 'lang': 'ru', 'status': status,
  'items': [
    {'id': 'i1', 'name': 'Хлеб', 'quantity': 1, 'unit': 'PCS', 'price': 50, 'total': 50, 'status': 'FOUND'},
  ],
  'itemsTotal': 50, 'deliveryFee': 10, 'total': 60, 'isOwner': true, 'phone': '992901234567',
  'can': {'edit': true, 'confirm': true},
  'savedAddresses': [
    {'id': 'a1', 'text': 'Рудаки 10, кв 5', 'isDefault': true},
    {'id': 'a2', 'text': 'Айни 20, кв 7', 'isDefault': false},
  ],
};

ChatMessage _msg(String id, String text, {bool mine = false, Map<String, dynamic>? meta, String? orderId}) => ChatMessage.fromJson({
  'id': id, 'direction': mine ? 'IN' : 'OUT', 'author': mine ? 'CUSTOMER' : 'BOT', 'text': text, 'meta': meta, 'orderId': orderId,
  'createdAt': '2026-12-28T05:0$id:00Z',
});

void main() {
  final verified = CustomerProfile.fromJson(sampleCustomer);
  final quiet = <Override>[
    orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty()),
    chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
  ];
  final bar = find.byKey(const ValueKey('action-bar'));

  test('saysYes: the same examples as on the server', () {
    const yes = [
      'да', 'Да', 'ДА!', 'да да', 'ок', 'Ок.', 'ok', 'OK', 'окей', 'хорошо', 'верно', 'подтверждаю', 'Подтверждаю заказ', 'да, подтверждаю', 'да, всё верно',
      'всё верно, спасибо', 'согласна', 'хорошо, спасибо!', 'ҳа', 'Ҳа', 'ха', 'хуб', 'Хуб!', 'майлаш', 'розӣ', 'рози', 'ҳа, розӣ', 'розӣ ҳастам', 'ҳа, майлаш',
      'тасдиқ мекунам', 'дуруст аст', 'хуб, рахмат', 'ha', 'mayli', '👍', '👍🏻', 'да 👍',
    ];
    const no = [
      '', ' ', 'да, но без хлеба', 'да только без хлеба', 'ок, а когда привезёте?', 'да?', 'верно?', 'да, 2 кг', 'да 2', 'нет', 'да нет', 'не верно', 'неверно',
      'не подтверждаю', 'хорошо, позвоните мне', 'да, и молоко', 'ок молоко 2', 'хуб, лекин бе нон', 'ҳа, 2 кг', 'не', 'розӣ нестам', 'хуб нест', 'спасибо', 'рахмат',
      'заказ', 'хлеб', 'отмените', 'адрес другой', null,
    ];
    for (final t in yes) {
      expect(saysYes(t), isTrue, reason: t);
    }
    for (final t in no) {
      expect(saysYes(t), isFalse, reason: '$t');
    }
    expect(saysYes('да, заказ №1311', [1311]), isTrue);
    expect(saysYes('да, заказ №1311', [1290]), isFalse);
  });

  test('item count: a line or a comma is an item, «1,5 кг» is not two, several words are for the catalog', () {
    expect(countLines('молоко 2, хлеб\n\nсахар 1,5 кг\n10'), 3);
    expect(countUnsure('молоко 2 л\nхлеб 3'), isFalse);
    expect(countUnsure('хлеб сахар'), isTrue);
    expect(countLines(''), 0);
  });

  testWidgets('home: the pinned «Send» appears only when the usual one is out of view and counts the items (360px)', (tester) async {
    useNarrowPhone(tester, height: 640);
    final env = await TestEnv.create();
    final lists = _Lists(ApiClient(env.store));
    // витрина длинная — записку можно прокрутить целиком за край
    final sections = [for (var i = 0; i < 12; i++) AppSection.fromJson({'id': '$i', 'slug': '$i', 'name': 'Раздел $i', 'kind': 'GOODS'})];
    await tester.pumpWidget(env.homeApp(sections: sections, overrides: [listsRepoProvider.overrideWithValue(lists)]));
    await tester.pumpAndSettle();
    expect(bar, findsNothing); // отправлять нечего

    await tester.enterText(find.byKey(const ValueKey('list-note-text')), 'молоко 2\nхлеб сахар');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(lists.counted, ['молоко 2\nхлеб сахар']);

    final button = find.byKey(const ValueKey('list-note-submit'));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    expect(bar, findsNothing);

    // прокрутили к витрине: записка остаётся живой, а «Отправить» закреплена
    FocusManager.instance.primaryFocus?.unfocus();
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(const ValueKey('list-note-submit'), skipOffstage: false)).bottom, lessThan(64)); // под шапкой
    expect(bar, findsOneWidget);
    expect(find.text('Отправить · 3 товара'), findsOneWidget);
    expect(tester.takeException(), isNull);

    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('list-note-text')), 'Вы работаете?');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.descendant(of: bar, matching: find.text('Отправить')), findsOneWidget); // вопрос — без счёта
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('home: with the keyboard open the pinned button is above it', (tester) async {
    useNarrowPhone(tester, height: 640);
    final env = await TestEnv.create();
    await tester.pumpWidget(env.homeApp(overrides: [listsRepoProvider.overrideWithValue(_Lists(ApiClient(env.store)))]));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('list-note-text')), 'хлеб\nсоль');
    tester.view.viewInsets = const FakeViewPadding(bottom: 560);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(find.text('Отправить · 2 товара'), findsOneWidget);
    expect(tester.getRect(bar).bottom, lessThanOrEqualTo(640 - 280));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('cart: «total and checkout» is pinned; an empty form puts the cursor into the first field (tg, 360px)', (tester) async {
    useNarrowPhone(tester, height: 640);
    final env = await TestEnv.create(lang: 'tg');
    await tester.pumpWidget(env.app(const CartScreen(), overrides: [myOrdersProvider.overrideWith((ref) async => const [])]));
    final cart = ProviderScope.containerOf(tester.element(find.byType(CartScreen))).read(cartProvider.notifier);
    for (var i = 0; i < 4; i++) {
      cart.add(Product.fromJson({'id': '$i', 'slug': '$i', 'name': 'Нон $i', 'price': 5, 'unit': 'PCS', 'inStock': true}));
    }
    await tester.pumpAndSettle();
    expect(find.descendant(of: bar, matching: find.text('30 сомонӣ')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sticky-checkout')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final name = find.descendant(of: find.byType(AppTextField).first, matching: find.byType(EditableText));
    expect(tester.widget<EditableText>(name).focusNode.hasFocus, isTrue);
    expect(tester.getRect(name).top, inInclusiveRange(0, 640));

    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(bar, findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('chat: «да» under a waiting order gives the confirm button; it confirms with the address chosen in the card', (tester) async {
    useNarrowPhone(tester, height: 1600);
    final env = await TestEnv.create(profile: verified, session: true);
    final lists = _Lists(ApiClient(env.store), view: OrderView.fromJson(_order('AWAITING_CLIENT')));
    Future<void> open(List<ChatMessage> messages) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        env.app(
          const ChatScreen(isRootTab: true),
          overrides: [
            ...quiet,
            chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, ChatState(started: true, messages: messages))),
            listsRepoProvider.overrideWithValue(lists),
            myOrdersProvider.overrideWith(
              (ref) async => [OrderListItem.fromJson({'id': 'o1', 'number': 7, 'status': lists.view!.status.api, 'total': 60})],
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    final ready = _msg('1', 'Заказ готов', meta: {'kind': 'selection', 'token': 't1', 'orderId': 'o1', 'number': 7, 'total': 60});
    final label = find.text('Подтвердить заказ №7 · 60 сом.');
    await open([ready, _msg('2', 'да, но без хлеба', mine: true)]);
    expect(label, findsNothing);

    await open([ready, _msg('2', 'Да', mine: true)]);
    expect(label, findsOneWidget);
    await tester.tap(find.textContaining('Айни 20').first);
    await tester.pumpAndSettle();
    await tester.tap(label);
    await tester.pumpAndSettle();
    expect(lists.confirmed, ['a2']);
    expect(label, findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('chat: old messages of a cancelled or delivered order promise nothing', (tester) async {
    final env = await TestEnv.create();
    Future<void> show(Map<String, dynamic> meta, String text, {bool cancelled = false}) async {
      await tester.pumpWidget(env.app(Scaffold(body: ChatBubble(message: _msg('1', text, meta: {'kind': 'status', 'number': 7, ...meta}), cancelled: cancelled))));
      await tester.pumpAndSettle();
    }

    const edited = 'Изменения в заказе №7:\n• нет товара: Сахар\nНовая сумма: 40 сом.';
    await show({'event': 'edited', 'brief': {'ru': 'Не было товара: Сахар', 'tg': 'Ин мол набуд: Шакар'}}, edited, cancelled: true);
    expect(find.text('Не было товара: Сахар'), findsOneWidget);
    await show({'event': 'edited'}, edited, cancelled: true);
    expect(find.text('Изменения в заказе №7:\n• нет товара: Сахар'), findsOneWidget);
    await show({'event': 'edited'}, edited);
    expect(find.text(edited), findsOneWidget);
    const late = 'Доставка задерживается, сообщим новое время';
    await show({'event': 'delayed'}, late);
    expect(find.text(late), findsOneWidget);
    await show({'event': 'delayed', 'orderDone': true}, late);
    expect(find.text('Доставка задерживалась'), findsOneWidget);
  });

  testWidgets('catalog: goods hidden by the filter — says so and shows them all', (tester) async {
    useNarrowPhone(tester, height: 800);
    final env = await TestEnv.create();
    var resets = 0;
    await tester.pumpWidget(
      env.app(
        const SizedBox(),
        router: GoRouter(routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Scaffold(
              body: Consumer(
                builder: (context, ref, _) =>
                    CustomScrollView(slivers: pagedProductSlivers(context, ref, const ProductQuery(q: 'молоко', promo: true), onReset: () => resets++)),
              ),
            ),
          ),
        ]),
        overrides: [productPagerProvider.overrideWith2(_Pager.new)],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Со скидкой «молоко» нет'), findsOneWidget);
    await tester.tap(find.text('Показать все 7'));
    expect(resets, 1);
  });

  testWidgets('sections: three tiles leave no hole — the last one is full width', (tester) async {
    useNarrowPhone(tester);
    final env = await TestEnv.create();
    final sections = [for (final n in ['Продукты', 'Стройматериалы', 'Помощь с адресом']) AppSection.fromJson({'id': n, 'slug': n, 'name': n, 'kind': 'GOODS'})];
    await tester.pumpWidget(env.app(Scaffold(body: SectionTiles(sections: sections, compact: true))));
    await tester.pumpAndSettle();
    final cards = find.byType(AppCard);
    expect(cards, findsNWidgets(3));
    expect(tester.getSize(cards.at(2)).width, 360);
    expect(tester.getSize(cards.at(0)).width, lessThan(180));
    expect(tester.getSize(cards.at(2)).height, tester.getSize(cards.at(0)).height);
  });
}
