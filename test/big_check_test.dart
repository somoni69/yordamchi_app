import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/format/format.dart';
import 'package:yordamchi/core/i18n/i18n.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/cart/cart_screen.dart';
import 'package:yordamchi/features/catalog/category_products_screen.dart';
import 'package:yordamchi/features/catalog/catalog_widgets.dart';
import 'package:yordamchi/features/catalog/product_pager.dart';
import 'package:yordamchi/features/catalog/product_screen.dart';
import 'package:yordamchi/features/chat/chat_screen.dart';
import 'package:yordamchi/features/orders/order_screen.dart';
import 'package:yordamchi/features/orders/orders_providers.dart';
import 'package:yordamchi/features/profile/info_page_screen.dart';
import 'package:yordamchi/features/profile/profile_widgets.dart';
import 'package:yordamchi/features/requests/request_screen.dart';
import 'package:yordamchi/router.dart';
import 'package:yordamchi/shared/widgets/widgets.dart';

import 'account_test_utils.dart';

/// «Большая проверка» сайта (25–26.12.2026): мелкие неудобства, перенесённые в приложение.
class _Orders extends ListsRepo {
  _Orders(super.api, this.view);

  final OrderView? view;

  @override
  Future<OrderView> order(String id) async => view ?? (throw const ApiException(404, 'нет'));
}

class _Requests extends RequestsRepo {
  _Requests(super.api, this.req);

  final ServiceRequest? req;

  @override
  Future<ServiceRequest> get(String id) async => req ?? (throw const ApiException(404, 'нет'));
}

class _Settings extends SettingsRepo {
  _Settings(super.api, this.onAsk);

  final VoidCallback onAsk;

  @override
  Future<PublicSettings> publicSettings() async {
    onAsk();
    return samplePublicSettings;
  }
}

class _EmptyPager extends ProductPager {
  _EmptyPager(super.query);

  @override
  Future<PagedProducts> build() async => const PagedProducts(items: [], page: 1, pages: 1, total: 0);
}

Map<String, dynamic> _order(String status, {bool pickup = false}) => {
  'id': 'o1', 'number': 7, 'token': 't', 'channel': 'IOS', 'source': 'LIST', 'lang': 'ru', 'status': status, 'items': const [],
  'itemsTotal': 50, 'deliveryFee': 10, 'total': 60, 'isOwner': true, 'pickup': pickup,
  'timeline': [
    for (final s in ['LIST_RECEIVED', 'AWAITING_CLIENT', 'CONFIRMED', 'WITH_COURIER', 'DELIVERED']) {'status': s, 'done': true, 'current': s == 'WITH_COURIER'},
  ],
};

Map<String, dynamic> _address(String status) => {
  'id': 'r1', 'number': 12, 'status': status, 'form': 'ADDRESS', 'kind': 'FIND',
  'section': {'id': 's', 'slug': 'pomosh-s-adresom', 'name': 'Помощь с адресом', 'icon': 'map-pin'},
  'description': 'Где аптека', 'contactName': 'Али', 'phone': '+992 90 123 45 67', 'canReply': status == 'ANSWERED',
  'answer': {'address': 'Рудаки 45'}, 'cancelledByClient': status == 'CANCELLED',
};

void main() {
  final verified = CustomerProfile.fromJson(sampleCustomer);

  /// Экран внутри маршрутов: любой переход показывает свой адрес.
  Future<void> open(WidgetTester tester, TestEnv env, Widget screen, List<Override> overrides, {bool realSettings = false}) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      env.app(
        const SizedBox(),
        realSettings: realSettings,
        router: GoRouter(
          routes: [GoRoute(path: '/', builder: (_, s) => s.uri.hasQuery ? Scaffold(body: Text('→ ${Uri.decodeFull('${s.uri}')}')) : screen)],
          errorBuilder: (_, s) => Scaffold(body: Text('→ ${Uri.decodeFull('${s.uri}')}')),
        ),
        overrides: [
          orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty()),
          requestChangedStreamProvider.overrideWith((ref) => const Stream<RequestChangedEvent>.empty()),
          chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
          ...overrides,
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  test('phone: digits typed before the country code are not lost', () {
    TextEditingValue type(String old, int at, String typed) => PhoneInputFormatter().formatEditUpdate(
      TextEditingValue(text: old, selection: TextSelection.collapsed(offset: at)),
      TextEditingValue(text: old.replaceRange(at, at, typed), selection: TextSelection.collapsed(offset: at + typed.length)),
    );
    for (var at = 0; at <= 5; at++) {
      expect(type('+992 ', at, '9').text, '+992 9', reason: 'каретка $at');
    }
    expect(type('+992 ', 0, '+992901234567').text, '+992 90 123 45 67');
    expect(type('+992 90', 0, '1').text, '+992 90 1');
    expect(type('+992 90', 7, '1').text, '+992 90 1');
  });

  test('promo date: a far one has the year', () {
    final now = DateTime.utc(2026, 12, 28);
    expect(dateUntil('2027-01-05T10:00:00Z', 'ru', now), '5 января');
    expect(dateUntil('2027-12-20T10:00:00Z', 'ru', now), '20 декабря 2027');
    expect(dateUntil('2027-12-20T10:00:00Z', 'tg', now), '20 декабр 2027');
  });

  testWidgets('order: pickup step, cancelled without «pay on delivery», someone else\'s order leads to the chat', (tester) async {
    useNarrowPhone(tester);
    final env = await TestEnv.create(profile: verified, session: true);
    Future<void> order(Map<String, dynamic>? j) => open(tester, env, const OrderScreen(id: 'o1'), [
      listsRepoProvider.overrideWithValue(_Orders(ApiClient(env.store), j == null ? null : OrderView.fromJson(j))),
    ]);

    await order(_order('WITH_COURIER', pickup: true));
    expect(find.text('Курьер едет'), findsNothing);
    expect(find.textContaining('Оплата при доставке'), findsOneWidget);
    await order(_order('CANCELLED'));
    expect(find.textContaining('Оплата при доставке'), findsNothing);

    await order(null);
    expect(find.text('Войти'), findsNothing);
    await tester.tap(find.text('Написать в чат'));
    await tester.pumpAndSettle();
    expect(find.text('→ /chat'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('request: new one after cancelling, old answer is marked, the chat gets a draft (360px, tg)', (tester) async {
    useNarrowPhone(tester);
    final env = await TestEnv.create(profile: verified, session: true, lang: 'tg');
    Future<void> request(String? status) => open(tester, env, const RequestScreen(id: 'r1'), [
      requestsRepoProvider.overrideWithValue(_Requests(ApiClient(env.store), status == null ? null : ServiceRequest.fromJson(_address(status)))),
    ]);

    await request('ANSWERED');
    expect(find.text('Ҷавоби пешина'), findsNothing);
    await request('DONE');
    expect(find.text('Ҷавоби пешина'), findsNothing);
    await request('IN_PROGRESS');
    expect(find.text('Ҷавоби пешина'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('req-write-chat')));
    await tester.pumpAndSettle();
    expect(find.text('→ /chat?draft=Оид ба дархости №12: '), findsOneWidget);

    await request('CANCELLED');
    await tester.tap(find.byKey(const ValueKey('req-new')));
    await tester.pumpAndSettle();
    expect(find.text('→ /section/pomosh-s-adresom'), findsOneWidget);

    await request(null);
    await tester.tap(find.text('Ба чат навиштан'));
    await tester.pumpAndSettle();
    expect(find.text('→ /chat'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('chat: the draft waits in the field', (tester) async {
    final env = await TestEnv.create(profile: verified, session: true);
    await open(tester, env, const ChatScreen(draft: 'По заявке №12: '), [
      chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, const ChatState(started: true))),
      myOrdersProvider.overrideWith((ref) async => const []),
    ]);
    expect(find.text('По заявке №12: '), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('catalog: no empty subcategories; emptiness because of filters offers to reset them', (tester) async {
    useNarrowPhone(tester, height: 800);
    final env = await TestEnv.create();
    Map<String, dynamic> cat(String slug, int n, [List<Object> children = const []]) =>
        {'id': slug, 'slug': slug, 'name': slug, 'isActive': true, 'productCount': n, 'children': children};
    await open(tester, env, const CategoryProductsScreen(slug: 'food'), [
      categoriesProvider.overrideWith((ref) async => [Category.fromJson(cat('food', 3, [cat('milk', 3), cat('fish', 0)]))]),
      productPagerProvider.overrideWith2(_EmptyPager.new),
    ]);
    expect(find.text('milk'), findsOneWidget);
    expect(find.text('fish'), findsNothing);
    expect(find.byKey(const ValueKey('empty-reset')), findsNothing);

    tester.widget<FilterBar>(find.byType(FilterBar)).onChanged(const CatalogFilters(inStock: true));
    await tester.pumpAndSettle();
    expect(find.textContaining('По выбранным фильтрам'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('empty-reset')));
    await tester.pumpAndSettle();
    expect(find.textContaining('По выбранным фильтрам'), findsNothing);
  });

  testWidgets('product: «no photo» caption; out of stock goes to the list with its name', (tester) async {
    final env = await TestEnv.create();
    await open(tester, env, const ProductScreen(slug: 'p'), [
      productProvider('p').overrideWith((ref) async => Product.fromJson({'id': 'p', 'slug': 'p', 'name': 'Молоко', 'price': 10, 'unit': 'PCS', 'inStock': false})),
    ]);
    expect(find.text('Фото пока нет'), findsOneWidget);
    await tester.tap(find.byType(AppButton).last);
    await tester.pumpAndSettle();
    expect(find.text('→ ${Uri.decodeFull(AppRoutes.blankAdd('Молоко'))}'), findsOneWidget);
  });

  testWidgets('cart: the delivery fee is checked again on return to the app', (tester) async {
    final env = await TestEnv.create();
    var asked = 0;
    await open(tester, env, const CartScreen(), [settingsRepoProvider.overrideWithValue(_Settings(ApiClient(env.store), () => asked++))], realSettings: true);
    final before = asked;
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pumpAndSettle();
    expect(asked, before + 1);
  });

  testWidgets('info page: «[words](/address)» is a link, the markup is not shown', (tester) async {
    final env = await TestEnv.create();
    await open(tester, env, const InfoPageScreen(slug: 'vacancies'), [
      infoPageProvider('vacancies').overrideWith(
        (ref) async => InfoPage.fromJson({'slug': 'vacancies', 'titleRu': 'Вакансии', 'bodyRu': '[«Контакты»](/info/contacts) — пишите нам.'}),
      ),
    ]);
    expect(find.textContaining('](/info'), findsNothing);
    final text = find.textContaining('«Контакты» — пишите нам.');
    await tester.tapAt(tester.getTopLeft(text) + const Offset(20, 12));
    await tester.pumpAndSettle();
    expect(find.text('→ /info/contacts'), findsOneWidget);
  });

  testWidgets('language: the pill slides, typed text and scroll stay', (tester) async {
    final env = await TestEnv.create();
    final scroll = ScrollController(initialScrollOffset: 60);
    addTearDown(scroll.dispose);
    await open(
      tester,
      env,
      Scaffold(
        body: Consumer(
          builder: (context, ref, _) => ListView(
            controller: scroll,
            children: [
              const SizedBox(height: 100),
              const TextField(),
              LanguageSegments(value: ref.watch(localeProvider), onChanged: (l) => ref.read(localeProvider.notifier).set(l)),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      ),
      const [],
    );
    await tester.enterText(find.byType(TextField), 'хлеб, молоко');
    final offset = scroll.offset;
    final pill = find.byKey(const ValueKey('lang-pill'));
    final from = tester.getTopLeft(pill).dx;
    await tester.tap(find.text('Тоҷикӣ'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final mid = tester.getTopLeft(pill).dx;
    await tester.pumpAndSettle();
    final to = tester.getTopLeft(pill).dx;
    expect(mid, allOf(greaterThan(from), lessThan(to)));
    expect(find.text('хлеб, молоко'), findsOneWidget);
    expect(scroll.offset, offset);
  });
}
