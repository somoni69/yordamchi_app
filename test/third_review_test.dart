import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/app.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/api/session.dart';
import 'package:yordamchi/core/i18n/i18n.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/core/storage.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/cart/cart_controller.dart';
import 'package:yordamchi/features/cart/cart_screen.dart';
import 'package:yordamchi/features/catalog/section_screen.dart';
import 'package:yordamchi/features/chat/notify_buttons.dart';
import 'package:yordamchi/features/home/contact_sheet.dart';
import 'package:yordamchi/features/orders/order_screen.dart';
import 'package:yordamchi/features/orders/orders_providers.dart';
import 'package:yordamchi/features/orders/orders_screen.dart';
import 'package:yordamchi/features/selection/selection_screen.dart';
import 'package:yordamchi/shared/widgets/address_fields.dart';

import 'account_test_utils.dart';

/// Третья проверка сайта (ТЗ 23.12.2026) — те же решения в приложении.
class _Repo extends ListsRepo {
  _Repo(super.api, {this.view, this.list = const []});

  final OrderView? view;
  final List<OrderListItem> list;

  @override
  Future<OrderView> order(String id) async => view!;

  @override
  Future<OrderListPage> orders({int page = 1}) async => OrderListPage(items: list, total: list.length, page: 1, pages: 1);

  @override
  Future<RepeatLines> repeatLines(String id) async => RepeatLines(id: id, number: 1, text: 'Шир 1 л — 2 дона\nНон — 1 дона');
}

class _Cart extends CartController {
  _Cart(this._initial);

  final List<CartLine> _initial;

  @override
  List<CartLine> build() => _initial;

  @override
  Future<int> refreshPrices() async => 0;
}

OrderView _order(String status, {String id = 'o1', Map<String, dynamic> extra = const {}}) => OrderView.fromJson({
  'id': id,
  'number': 77,
  'token': 'tok',
  'status': status,
  'channel': 'ANDROID',
  'source': 'LIST',
  'lang': 'tg',
  'itemsTotal': 50,
  'deliveryFee': 10,
  'total': 60,
  'timeline': [
    {'status': 'PICKING', 'done': true, 'current': status == 'PICKING'},
    {'status': 'WITH_COURIER', 'done': status == 'WITH_COURIER', 'current': status == 'WITH_COURIER'},
  ],
  ...extra,
});

OrderListItem _row(String id, int number, String status, {int items = 2, List<String> preview = const []}) => OrderListItem.fromJson({
  'id': id,
  'number': number,
  'status': status,
  'channel': 'IOS',
  'createdAt': '2026-12-23T05:00:00Z',
  'total': 1234.5,
  'itemsCount': items,
  'preview': preview,
  'title': 'Молоко, хлеб, яйца',
  'canRepeat': true,
});

Product _product(String id, String name) =>
    Product.fromJson({'id': id, 'slug': id, 'name': name, 'price': 10, 'unit': 'PCS', 'inStock': true, 'isActive': true});

final _vagueCustomer = {
  ...sampleCustomer,
  'onboarded': true,
  'addresses': [
    {'id': 'a1', 'text': 'Tajikistan', 'isDefault': true},
  ],
};

final _noOrderEvents = orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty());

void main() {
  test('usable addresses: a city alone is offered for fixing, not for delivery', () {
    const vague = Address(id: 'v', text: 'Tajikistan', isDefault: true);
    const landmark = Address(id: 'l', text: 'Душанбе', landmark: 'аптека', isDefault: false);
    const point = Address(id: 'p', text: 'Душанбе', lat: 38.5, lng: 68.7, isDefault: false);
    const street = Address(id: 's', text: 'Рудаки 10', isDefault: false);
    expect(usableAddresses([vague, landmark, point, street]).map((a) => a.id), ['l', 'p', 's']);
    expect(draftForUnsaved([vague]).text, 'Tajikistan');
    expect(draftForUnsaved([vague], prefsAddress: 'Рудаки 10').text, 'Рудаки 10');

    final profile = CustomerProfile.fromJson(_vagueCustomer);
    expect(isContactKnown(profile), isFalse);
    expect(isContactKnown(profile, needAddress: false), isTrue);
  });

  test('checkout accepts a vague address only with the point of the order', () {
    Map<String, String> check({bool hasPoint = false}) => validateCheckout(
      address: 'Душанбе',
      phone: '+992 90 123 45 67',
      phone2: '',
      errAddress: 'short',
      errPhone: 'phone',
      errVagueAddress: 'vague',
      hasPoint: hasPoint,
    );
    expect(check()['address'], 'vague');
    expect(check(hasPoint: true), isEmpty);
  });

  test('home orders: waiting for the client first, then courier, then newest', () {
    final rows = [_row('a', 4, 'PICKING'), _row('b', 3, 'WITH_COURIER'), _row('c', 2, 'AWAITING_CLIENT'), _row('d', 1, 'DELIVERED')];
    expect(activeOrdersByUrgency(rows).map((o) => o.id), ['c', 'b', 'a']);
    expect(repeatableOrder(rows)?.id, 'd');
    expect(repeatableOrder(rows.take(3).toList()), isNull);
  });

  testWidgets('Home of a returning client: current order, list field, repeat fills the list at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 1400);
    final env = await TestEnv.create(
      profile: CustomerProfile.fromJson({...sampleCustomer, 'onboarded': true}),
      session: true,
      lang: 'tg',
    );
    final repo = _Repo(
      ApiClient(env.store),
      list: [_row('o3', 3, 'PICKING'), _row('o2', 2, 'AWAITING_CLIENT'), _row('o1', 1, 'DELIVERED', items: 5)],
    );
    await tester.pumpWidget(env.homeApp(overrides: [listsRepoProvider.overrideWithValue(repo), _noOrderEvents]));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Ба шумо чӣ биёрем?'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('home-current-order')), matching: find.text('Молҳо тайёранд — санҷед')), findsOneWidget);
    expect(find.text('Боз 1 фармоиш дар кор'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-how-it-works')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('home-repeat-last')));
    await tester.pumpAndSettle();
    // Заказ не создаётся: товары легли в поле, клиент отправит сам.
    expect(find.text('Шир 1 л — 2 дона\nНон — 1 дона'), findsOneWidget);
    expect(find.byKey(const ValueKey('list-note-repeat')), findsOneWidget);
    expect(find.textContaining('order-'), findsNothing);
  });

  testWidgets('Order screen: late answer offers chat; courier replaces the notify question', (tester) async {
    useNarrowPhone(tester, height: 1600);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    Future<void> open(OrderView o) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        env.app(
          const OrderScreen(id: 'o1'),
          overrides: [listsRepoProvider.overrideWithValue(_Repo(ApiClient(env.store), view: o)), _noOrderEvents],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
    }

    await open(_order('PICKING', extra: {'answer': 'Оператор дер мекунад'}));
    expect(find.byKey(const ValueKey('order-write-chat')), findsNothing);
    expect(find.byType(TelegramNotifyBlock), findsOneWidget);
    expect(find.text('Молҳоро интихоб мекунем'), findsOneWidget); // статус назван один раз

    await open(_order('PICKING', extra: {'answer': 'Оператор дер мекунад', 'answerLate': true}));
    expect(find.byKey(const ValueKey('order-write-chat')), findsOneWidget);

    await open(_order('WITH_COURIER', extra: {
      'courier': {'name': 'Рустам', 'phone': '+992 93 111 22 33'},
    }));
    expect(find.byKey(const ValueKey('courier-card')), findsOneWidget);
    expect(find.text('Занг задан'), findsOneWidget);
    expect(find.byType(TelegramNotifyBlock), findsNothing);
    expect(find.text('Курйер дар роҳ аст'), findsOneWidget);

    await open(_order('DELIVERED', extra: {
      'courier': {'name': 'Рустам', 'phone': '+992 93 111 22 33'},
    }));
    expect(find.byKey(const ValueKey('courier-card')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Order card fits 320px in tg with a long status', (tester) async {
    tester.view.physicalSize = const Size(640, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final env = await TestEnv.create(lang: 'tg');
    await tester.pumpWidget(
      env.app(
        Scaffold(
          body: ListView(
            children: [
              OrderRow(order: _row('o1', 1168, 'AWAITING_CLIENT')),
              OrderRow(order: _row('o2', 1169, 'DELIVERED'), onRepeat: () {}),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Такрор кардан'), findsOneWidget);
  });

  testWidgets('Cart: removed line can be returned to its place for 10 seconds', (tester) async {
    useNarrowPhone(tester, height: 1600);
    final env = await TestEnv.create();
    await tester.pumpWidget(
      env.app(
        const CartScreen(),
        overrides: [
          sectionsProvider.overrideWith((ref) async => const []),
          cartProvider.overrideWith(
            () => _Cart([
              CartLine(product: _product('p1', 'Бананы'), quantity: 3),
              CartLine(product: _product('p2', 'Хлеб'), quantity: 1),
            ]),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(CartScreen)));
    List<String> lines() => [for (final l in container.read(cartProvider)) '${l.product.id}:${l.quantity.toInt()}'];

    await tester.tap(find.byTooltip('Удалить из корзины').first);
    await tester.pumpAndSettle();
    expect(lines(), ['p2:1']);
    expect(find.text('Вы удалили: Бананы'), findsOneWidget);
    await tester.tap(find.text('Вернуть'));
    await tester.pumpAndSettle();
    expect(lines(), ['p1:3', 'p2:1']);

    await tester.tap(find.byTooltip('Удалить из корзины').first);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Вернуть'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Вернуть'), findsNothing);
    expect(lines(), ['p2:1']);
  });

  testWidgets('Contact sheet prefills a vague profile address and asks to complete it', (tester) async {
    useNarrowPhone(tester, height: 1100);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(_vagueCustomer), session: true, lang: 'tg');
    await tester.pumpWidget(
      env.app(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(onPressed: () => showContactSheet(context), child: const Text('open')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Tajikistan'), findsOneWidget);
    expect(find.byKey(const ValueKey('address-note')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('addr-landmark')), 'назди дорухона');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('address-note')), findsNothing);
  });

  testWidgets('Service form: profile replaces the previous request contacts, category error is above the tiles', (tester) async {
    useNarrowPhone(tester, height: 2600);
    final env = await TestEnv.create(lang: 'ru');
    await env.prefs.setString('ydm.delivery.name', 'Старое имя');
    await env.prefs.setString('ydm.delivery.phone', '992900000001');
    await tester.pumpWidget(
      env.app(
        const SectionScreen(slug: 'uslugi'),
        overrides: [
          sectionProvider('uslugi').overrideWith(
            (ref) async => SectionDetail.fromJson({
              'id': 's1',
              'slug': 'uslugi',
              'name': 'Услуги',
              'icon': 'wrench',
              'kind': 'REQUEST',
              'form': 'SERVICE',
              'categories': [
                {'id': 'c1', 'slug': 'santehnik', 'name': 'Сантехник', 'isActive': true},
              ],
            }),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Старое имя'), findsOneWidget);

    await env.store.setProfile(CustomerProfile.fromJson(sampleCustomer));
    await tester.pumpAndSettle();
    expect(find.text('Старое имя'), findsNothing);
    expect(find.text('Фарход'), findsOneWidget);
    expect(find.text('+992 90 123 45 67'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rf-submit')));
    await tester.pumpAndSettle();
    final error = tester.getBottomLeft(find.byKey(const ValueKey('rf-category-error'))).dy;
    expect(error, lessThan(tester.getTopLeft(find.text('Сантехник')).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tabs: home is the list, /blank leads to it, typed search is cleared after leaving the catalog', (tester) async {
    final env = await TestEnv.create();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(env.prefs),
          sessionStoreProvider.overrideWithValue(SessionStore(env.prefs)),
          dictionariesProvider.overrideWithValue(env.dicts),
        ],
        child: const YordamchiApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Что вам привезти?'), findsOneWidget);
    final router = tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig! as GoRouter;
    String path() => router.routerDelegate.currentConfiguration.uri.toString();

    await tester.tap(find.text('Каталог').last);
    await tester.pumpAndSettle();
    expect(path(), '/catalog');
    await tester.enterText(find.byType(TextField).hitTestable(), 'чай');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.textContaining('«чай»'), findsWidgets);

    await tester.tap(find.text('Профиль'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Каталог').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('чай'), findsNothing);

    router.go('/blank?add=%D1%81%D0%BE%D0%BB%D1%8C');
    await tester.pumpAndSettle();
    expect(Uri.parse(path()).path, '/');
    expect(find.text('соль'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
