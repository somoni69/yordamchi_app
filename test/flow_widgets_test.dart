import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/api/session.dart';
import 'package:yordamchi/core/format/format.dart';
import 'package:yordamchi/core/i18n/fallback_localizations.dart';
import 'package:yordamchi/core/i18n/i18n.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/core/storage.dart';
import 'package:yordamchi/core/theme/app_theme.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/lists_repo.dart';
import 'package:yordamchi/data/repositories/catalog_repo.dart';
import 'package:yordamchi/data/repositories/settings_repo.dart';
import 'package:yordamchi/features/home/home_screen.dart';
import 'package:yordamchi/features/home/list_note.dart';
import 'package:yordamchi/features/orders/order_screen.dart';
import 'package:yordamchi/features/orders/order_widgets.dart';
import 'package:yordamchi/features/orders/orders_providers.dart';
import 'package:yordamchi/features/orders/orders_screen.dart';
import 'package:yordamchi/features/selection/selection_item_card.dart';
import 'package:yordamchi/features/selection/selection_screen.dart';

/// Подборка-образец (как ответ GET /selections/{token}).
Map<String, dynamic> sampleSelectionJson({String status = 'AWAITING_CLIENT'}) => {
      'id': 'o1',
      'number': 42,
      'token': 'tok',
      'status': status,
      'channel': 'IOS',
      'source': 'LIST',
      'lang': 'ru',
      'createdAt': '2026-12-05T09:30:00Z',
      'listText': 'молоко 2\nхлеб\nкартошка 3 кг\nмаракуйя',
      'listPhotos': [],
      'items': [
        {
          'id': 'i1',
          'position': 1,
          'sourceLine': 'молоко 2',
          'name': 'Молоко 3,2% 1 л',
          'unit': 'PCS',
          'isWeighted': false,
          'price': 14.5,
          'oldPrice': 16,
          'quantity': 2,
          'lineTotal': 29,
          'status': 'FOUND',
          'note': 'Взяли пожирнее',
          'alternatives': [],
        },
        {
          'id': 'i2',
          'position': 3,
          'sourceLine': 'картошка 3 кг',
          'name': 'Картофель',
          'unit': 'KG',
          'isWeighted': true,
          'price': 6,
          'quantity': 3,
          'lineTotal': 18,
          'status': 'REVIEW',
          'alternatives': [],
        },
        {
          'id': 'i3',
          'position': 2,
          'sourceLine': 'хлеб',
          'name': 'Хлеб белый',
          'unit': 'PCS',
          'isWeighted': false,
          'price': 5,
          'quantity': 1,
          'lineTotal': 5,
          'status': 'REMOVED',
          'alternatives': [],
        },
      ],
      'notFound': [
        {
          'id': 'i4',
          'position': 4,
          'sourceLine': 'маракуйя',
          'unit': 'PCS',
          'isWeighted': false,
          'price': 0,
          'quantity': 1,
          'lineTotal': 0,
          'status': 'NOT_FOUND',
        },
      ],
      'itemsTotal': 1222.5,
      'deliveryFee': 12,
      'total': 1234.5,
      'hasWeighted': true,
      'weightPending': true,
      'timeline': [
        {'status': 'LIST_RECEIVED', 'at': '2026-12-05T09:30:00Z', 'done': true, 'current': false},
        {'status': 'PICKING', 'at': '2026-12-05T09:40:00Z', 'done': true, 'current': false},
        {'status': 'AWAITING_CLIENT', 'at': '2026-12-05T10:00:00Z', 'done': false, 'current': true},
        {'status': 'CONFIRMED', 'done': false, 'current': false},
        {'status': 'ASSEMBLING', 'done': false, 'current': false},
        {'status': 'WITH_COURIER', 'done': false, 'current': false},
        {'status': 'DELIVERED', 'done': false, 'current': false},
      ],
      'can': {'edit': true, 'confirm': true, 'cancel': true, 'repeat': false},
      'isOwner': true,
      'knownPhone': '4567',
      'savedAddresses': [
        {'id': 'a1', 'text': 'ул. Рудаки, 10, кв. 5', 'isDefault': true},
      ],
    };

class FakeListsRepo extends ListsRepo {
  FakeListsRepo(super.api);

  OrderView? selectionView;
  OrderView? orderView;
  OrderListPage? ordersPage;
  final sent = <String?>[];
  final replaced = <(String, String)>[];
  Object? selectionError;

  @override
  Future<OrderView> replaceItem(String token, String itemId, String productId) async {
    replaced.add((itemId, productId));
    return selectionView!;
  }

  @override
  Future<OrderView> selection(String token) async {
    if (selectionError != null) throw selectionError!;
    return selectionView!;
  }

  @override
  Future<OrderView> order(String id) async => orderView!;

  @override
  Future<OrderListPage> orders({int page = 1}) async => ordersPage!;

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
    sent.add(text);
    return OrderView.fromJson({...sampleSelectionJson(status: 'LIST_RECEIVED'), 'id': 'new1'});
  }
}

void main() {

  late SharedPreferences prefs;
  late Dictionaries dicts;
  late FakeListsRepo repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'ydm.locale': 'ru'});
    prefs = await SharedPreferences.getInstance();
    dicts = await Dictionaries.load();
    repo = FakeListsRepo(ApiClient(SessionStore(prefs)));
  });

  Widget app(Widget home, {bool hasSession = true, List<dynamic> extra = const []}) {
    return ProviderScope(
      overrides: [
        ...extra.cast(),
        sharedPreferencesProvider.overrideWithValue(prefs),
        sessionStoreProvider.overrideWithValue(SessionStore(prefs)),
        dictionariesProvider.overrideWithValue(dicts),
        listsRepoProvider.overrideWithValue(repo),
        hasSessionProvider.overrideWithValue(hasSession),
        orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty()),
      ],
      child: Consumer(
        builder: (context, ref, _) {
          final lang = ref.watch(localeProvider);
          return MaterialApp(
            theme: AppTheme.light(),
            locale: lang.locale,
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            builder: (context, c) =>
                TranslatorScope(translator: ref.watch(translatorProvider), lang: lang, child: c!),
            home: home,
          );
        },
      ),
    );
  }

  /// Узкий телефон 360×780.
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  String t(String key, [Map<String, Object?>? vars]) => dicts.translator(AppLang.ru).t(key, vars);

  group('format', () {
    test('money groups thousands and keeps kopecks only when needed', () {
      expect(money(1234.5).replaceAll(RegExp(r'\s'), ' '), '1 234,50 сом.');
      expect(money(12), '12 сом.');
      expect(money(12, 'tg'), '12 сомонӣ');
      expect(qty(1.5, 'KG'), '1,5 кг');
    });
  });

  group('checkout validation', () {
    Map<String, String> v(String address, String phone, [String phone2 = '']) =>
        validateCheckout(address: address, phone: phone, phone2: phone2, errAddress: 'A', errPhone: 'P');

    test('valid form passes', () {
      expect(v('ул. Рудаки, 10', '+992 90 123 45 67'), isEmpty);
      expect(v('ул. Рудаки, 10', '+992 90 123 45 67', '+992 '), isEmpty);
    });

    test('short address, incomplete phones fail', () {
      expect(v('ул', '+992 90 123 45 67'), {'address': 'A'});
      expect(v('ул. Рудаки, 10', '+992 90 12'), {'phone': 'P'});
      expect(v('ул. Рудаки, 10', '+992 90 123 45 67', '+992 93 1'), {'phone2': 'P'});
    });

    test('mergeSelection keeps selection-only fields from previous view', () {
      final old = OrderView.fromJson(sampleSelectionJson());
      final fresh = OrderView.fromJson({...sampleSelectionJson(), 'isOwner': null, 'savedAddresses': null, 'knownPhone': null, 'total': 99});
      final m = mergeSelection(fresh, old);
      expect(m.total, 99);
      expect(m.isOwner, isTrue);
      expect(m.knownPhone, '4567');
      expect(m.savedAddresses.single.text, 'ул. Рудаки, 10, кв. 5');
    });
  });

  group('ListNote', () {
    testWidgets('empty submit shows note.empty and does not send', (tester) async {
      phone(tester);
      OrderView? sentOrder;
      await tester.pumpWidget(app(Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ListNote(onSent: (o) => sentOrder = o),
        ),
      )));
      await tester.pump();

      await tester.ensureVisible(find.byKey(const ValueKey('list-note-submit')));
      await tester.tap(find.byKey(const ValueKey('list-note-submit')));
      await tester.pump();

      expect(find.text(t('note.empty')), findsOneWidget);
      expect(repo.sent, isEmpty);
      expect(sentOrder, isNull);

      // Текст → ошибка пропадает, список уходит.
      await tester.enterText(find.byKey(const ValueKey('list-note-text')), 'молоко 2\nхлеб');
      await tester.pump();
      expect(find.text(t('note.empty')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('list-note-submit')));
      await tester.pumpAndSettle();
      expect(repo.sent, ['молоко 2\nхлеб']);
      expect(sentOrder?.id, 'new1');
      expect(tester.takeException(), isNull);
    });

    testWidgets('photo picker adds thumbnails up to the limit', (tester) async {
      phone(tester);
      await tester.pumpWidget(app(Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ListNote(photoPicker: (source, limit) async => List.generate(limit + 3, (i) => 'C:/nope/$i.jpg')),
        ),
      )));
      await tester.pump();
      await tester.tap(find.text(t('note.photo')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('app.flow.note.gallery')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(t('note.removePhoto')), findsNWidgets(10));
      expect(tester.takeException(), isNull);
    });
  });

  group('Selection', () {
    testWidgets('renders items, removed, not found, totals and checkout bar at 360px', (tester) async {
      phone(tester);
      repo.selectionView = OrderView.fromJson(sampleSelectionJson());
      await tester.pumpWidget(app(const SelectionScreen(token: 'tok')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text(t('selection.title', {'n': 42})), findsOneWidget);
      // Активные позиции — карточки; убранная — в блоке «Убрано».
      expect(find.byType(SelectionItemCard), findsNWidgets(2));
      expect(find.text('Молоко 3,2% 1 л'), findsOneWidget);
      expect(find.text('Вы написали: молоко 2'), findsOneWidget);
      expect(find.text('Взяли пожирнее'), findsOneWidget);
      expect(find.text(money(29)), findsOneWidget);
      expect(find.text(t('selection.weightNote')), findsOneWidget);
      expect(find.text(t('selection.removed')), findsOneWidget);
      expect(find.text('Хлеб белый'), findsOneWidget);
      expect(find.text('маракуйя'), findsOneWidget);
      // Итог в панели и в блоке сумм.
      final bar = tester.widget<Text>(find.byKey(const ValueKey('checkout-bar-total')));
      expect(bar.data, money(1234.5));
      await tester.ensureVisible(find.byKey(const ValueKey('totals-total')));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.byKey(const ValueKey('totals-total'))).data, money(1234.5));
      expect(find.text(t('order.weightPending')), findsOneWidget);
      // Форма предзаполнена сохранённым адресом по умолчанию и кнопкой «Другой адрес».
      await tester.ensureVisible(find.text(t('checkout.otherAddress')));
      await tester.pumpAndSettle();
      expect(find.text('ул. Рудаки, 10, кв. 5'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('confirm with empty phone shows validation errors', (tester) async {
      phone(tester);
      repo.selectionView = OrderView.fromJson({...sampleSelectionJson(), 'knownPhone': null});
      await tester.pumpWidget(app(const SelectionScreen(token: 'tok')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('app.flow.selection.confirm')));
      await tester.pumpAndSettle();
      expect(find.text('Не хватает 9 цифр. Пример: 90 123 45 67'), findsOneWidget);
      expect(find.text(t('app.flow.selection.checkForm')), findsOneWidget);
    });

    testWidgets('confirmed selection shows state screen', (tester) async {
      phone(tester);
      repo.selectionView = OrderView.fromJson({...sampleSelectionJson(status: 'CONFIRMED'), 'isOwner': false});
      await tester.pumpWidget(app(const SelectionScreen(token: 'tok')));
      await tester.pumpAndSettle();
      expect(find.text(t('selection.state.confirmed', {'n': 42})), findsOneWidget);
      expect(find.byType(CheckoutBar), findsNothing);
    });

    testWidgets('unknown token shows not-found state', (tester) async {
      phone(tester);
      repo.selectionError = const ApiException(404, 'Not found');
      await tester.pumpWidget(app(const SelectionScreen(token: 'bad')));
      await tester.pumpAndSettle();
      expect(find.text(t('selection.notFoundTitle')), findsOneWidget);
    });
  });

  group('Orders', () {
    testWidgets('order screen: collecting banner and list text', (tester) async {
      phone(tester);
      repo.orderView = OrderView.fromJson({...sampleSelectionJson(status: 'PICKING'), 'items': [], 'notFound': [], 'total': 0});
      await tester.pumpWidget(app(const OrderScreen(id: 'o1')));
      await tester.pump();
      await tester.pump();
      expect(find.descendant(of: find.byType(CollectingBanner), matching: find.text(t('order.collecting'))), findsOneWidget);
      await tester.scrollUntilVisible(find.byType(ListTextNote), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text(t('order.yourList')), findsOneWidget);
      expect(find.byType(ListTextNote), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox()); // остановить поллинг
    });

    testWidgets('order screen: selection ready card with total', (tester) async {
      phone(tester);
      repo.orderView = OrderView.fromJson(sampleSelectionJson());
      await tester.pumpWidget(app(const OrderScreen(id: 'o1')));
      await tester.pump();
      await tester.pump();
      expect(find.text(t('order.selectionReady')), findsOneWidget);
      expect(find.text(t('order.selectionReadyText', {'total': money(1234.5)})), findsOneWidget);
      expect(find.text(t('order.title', {'n': 42})), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('order screen without session asks to log in', (tester) async {
      phone(tester);
      await tester.pumpWidget(app(const OrderScreen(id: 'o1'), hasSession: false));
      await tester.pump();
      expect(find.text(t('order.notFoundTitle')), findsOneWidget);
    });

    testWidgets('orders history rows and empty state', (tester) async {
      phone(tester);
      repo.ordersPage = OrderListPage.fromJson({
        'items': [
          {
            'id': 'o1',
            'number': 42,
            'status': 'DELIVERED',
            'channel': 'IOS',
            'createdAt': '2026-12-05T09:30:00Z',
            'total': 1234.5,
            'itemsCount': 3,
            'preview': [],
            'title': 'Молоко, картофель',
            'canRepeat': true,
          },
          {
            'id': 'o2',
            'number': 43,
            'status': 'AWAITING_CLIENT',
            'channel': 'IOS',
            'total': 0,
            'itemsCount': 0,
            'preview': [],
            'title': 'Список',
            'canRepeat': true,
          },
        ],
        'total': 2,
        'page': 1,
        'pages': 1,
      });
      await tester.pumpWidget(app(const OrdersScreen()));
      await tester.pumpAndSettle();
      expect(find.byType(OrderRow), findsNWidgets(2));
      expect(find.text(money(1234.5)), findsOneWidget);
      // «Повторить» только у завершённого заказа.
      expect(find.text(t('order.repeat')), findsOneWidget);
      expect(find.text(t('status.AWAITING_CLIENT')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('orders empty state without session', (tester) async {
      phone(tester);
      await tester.pumpWidget(app(const OrdersScreen(), hasSession: false));
      await tester.pumpAndSettle();
      expect(find.text(t('account.noOrders')), findsOneWidget);
      expect(find.text(t('account.sendList')), findsOneWidget);
    });
  });

  testWidgets('TotalsBlock shows formatted money and truck delivery', (tester) async {
    await tester.pumpWidget(app(const Scaffold(
      body: TotalsBlock(itemsTotal: 1222.5, deliveryFee: 12, total: 1234.5),
    )));
    await tester.pump();
    expect(find.text(money(1222.5)), findsOneWidget);
    expect(find.text(money(12)), findsOneWidget);
    expect(find.text(money(1234.5)), findsOneWidget);
    expect(find.text(t('order.total')), findsOneWidget);

    await tester.pumpWidget(app(const Scaffold(
      body: TotalsBlock(itemsTotal: 500, deliveryFee: 0, needsTruck: true, truckFee: null, total: 500),
    )));
    await tester.pump();
    expect(find.text(t('order.delivery')), findsNothing);
    expect(find.text(t('order.truckDelivery')), findsOneWidget);
    expect(find.text(t('order.truckPending')), findsOneWidget);

    await tester.pumpWidget(app(const Scaffold(
      body: TotalsBlock(itemsTotal: 500, deliveryFee: 0, needsTruck: true, truckFee: 80, total: 580),
    )));
    await tester.pump();
    expect(find.text(money(80)), findsOneWidget);
    expect(find.text(money(580)), findsOneWidget);
  });

  group('Home', () {
    testWidgets('renders hero, off-hours note, promos, categories and steps at 360px in tg', (tester) async {
      // Узкий, но очень высокий экран — все секции строятся сразу.
      tester.view.physicalSize = const Size(1080, 12000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'ydm.locale': 'tg'});
      prefs = await SharedPreferences.getInstance();
      final product = {
        'id': 'p1',
        'slug': 'apple',
        'name': 'Себи сурх, Ҳисор',
        'price': 12.5,
        'oldPrice': 15,
        'discountPercent': 17,
        'unit': 'KG',
        'isWeighted': true,
        'inStock': true,
        'isActive': true,
      };
      await tester.pumpWidget(app(const HomeScreen(), hasSession: false, extra: [
        sectionsProvider.overrideWith((ref) async => [
              AppSection.fromJson({
                'id': 'sec1',
                'slug': 'produkty',
                'name': 'Хӯрокворӣ ва молҳои рӯзгор',
                'subtitle': 'Ҳар рӯз ба хона',
                'icon': 'shopping-basket',
                'kind': 'GOODS',
                'truckDelivery': false,
                'sortOrder': 0,
              }),
              AppSection.fromJson({
                'id': 'sec2',
                'slug': 'stroy',
                'name': 'Маводи сохтмонӣ',
                'subtitle': 'Семент, хишт, асбобҳо',
                'icon': 'brick-wall',
                'kind': 'GOODS',
                'truckDelivery': true,
                'sortOrder': 1,
              }),
              AppSection.fromJson({
                'id': 'sec3',
                'slug': 'uslugi',
                'name': 'Хизматрасонӣ',
                'subtitle': 'Сантехник, барқчӣ, усто',
                'icon': 'wrench',
                'kind': 'REQUEST',
                'form': 'SERVICE',
                'sortOrder': 2,
              }),
            ]),
        bannersProvider.overrideWith((ref) async => [
              BannerItem.fromJson({
                'id': 'b1',
                'title': 'Сабзавот ва мева',
                'subtitle': 'Пухта ва ширадор — барои ҳар рӯз',
                'link': '/section/produkty',
                'bg': '#FFE9C7',
              }),
              BannerItem.fromJson({
                'id': 'b2',
                'title': 'Тахфифҳои ҳафта',
                'subtitle': 'Молҳои аксия',
                'link': '/promo',
                'bg': '#E3F2D7',
              }),
            ]),
        newProductsProvider.overrideWith((ref) async => [
              Product.fromJson({...product, 'id': 'p2', 'slug': 'pear', 'name': 'Ноки тару тоза'}),
            ]),
        popularProductsProvider.overrideWith((ref) async => [
              Product.fromJson({...product, 'id': 'p3', 'slug': 'bread', 'name': 'Нони тандирӣ'}),
            ]),
        promotionsProvider.overrideWith((ref) async => [
              PromoItem.fromJson({'id': 'pr1', 'title': 'Акция', 'target': 'PRODUCT', 'product': product}),
            ]),
        categoriesProvider.overrideWith((ref) async => [
              Category.fromJson({'id': 'c1', 'slug': 'fruits', 'name': 'Мева ва сабзавоти тару тоза', 'productCount': 24}),
              Category.fromJson({'id': 'c2', 'slug': 'milk', 'name': 'Шир', 'productCount': 1}),
            ]),
        publicSettingsProvider.overrideWith((ref) async => PublicSettings.fromJson({
              'deliveryFee': 12,
              'work': {'isOpen': false, 'opensAt': '08:00', 'opensDay': 'tomorrow'},
            })),
      ]));
      await tester.pumpAndSettle();
      final tg = dicts.translator(AppLang.tg);
      expect(find.text(tg.t('start.send')), findsOneWidget);
      expect(find.textContaining(tg.t('chat.opens.tomorrow', {'time': '08:00'})), findsOneWidget);
      expect(find.text('TJ'), findsNothing); // переключатель языка убран с главной — он в «Настройках»
      expect(find.text('Маводи сохтмонӣ'), findsOneWidget);
      expect(find.text('Хизматрасонӣ'), findsOneWidget);
      expect(find.text('Сабзавот ва мева'), findsOneWidget);
      expect(find.text('Ноки тару тоза'), findsOneWidget);
      expect(find.text('Нони тандирӣ'), findsOneWidget);
      expect(find.text('Себи сурх, Ҳисор'), findsNothing); // меньше 4 товаров со скидкой — блока «Скидки» нет
      expect(find.text('Мева ва сабзавоти тару тоза'), findsOneWidget);
      expect(find.text(tg.t('chat.how.s3')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('selection renders brand variants and picks variant without overflow in tg', (tester) async {
    phone(tester);
    SharedPreferences.setMockInitialValues({'ydm.locale': 'tg'});
    prefs = await SharedPreferences.getInstance();
    final json = sampleSelectionJson();
    final items = [for (final e in json['items'] as List) Map<String, dynamic>.from(e as Map)];
    items[0] = {
      ...items[0],
      'variants': [
        {
          'id': 'v1',
          'name': 'Шир 3,2% 1 л',
          'brand': 'Шири Душанбе',
          'price': 14.5,
          'unit': 'PCS',
          'isWeighted': false,
          'selected': true,
        },
        {
          'id': 'v2',
          'name': 'Шир 3,2% 1 л',
          'brand': 'Almir',
          'price': 16,
          'unit': 'PCS',
          'isWeighted': false,
          'selected': false,
        },
      ],
    };
    json['items'] = items;
    repo.selectionView = OrderView.fromJson(json);
    await tester.pumpWidget(app(const SelectionScreen(token: 'tok')));
    await tester.pumpAndSettle();
    final tg = dicts.translator(AppLang.tg);
    expect(find.byType(VariantPicker), findsOneWidget);
    expect(find.text(tg.t('selection.chooseVariant')), findsOneWidget);
    expect(find.text('Шири Душанбе'), findsOneWidget);
    expect(find.text('Almir'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Almir'));
    await tester.pumpAndSettle();
    expect(repo.replaced, [('i1', 'v2')]);
  });

  testWidgets('selection renders without overflow in tg', (tester) async {
    phone(tester);
    SharedPreferences.setMockInitialValues({'ydm.locale': 'tg'});
    prefs = await SharedPreferences.getInstance();
    repo.selectionView = OrderView.fromJson(sampleSelectionJson());
    await tester.pumpWidget(app(const SelectionScreen(token: 'tok')));
    await tester.pumpAndSettle();
    expect(find.byType(SelectionItemCard), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
