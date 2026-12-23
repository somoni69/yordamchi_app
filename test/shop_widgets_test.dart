import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yordamchi/core/api/session.dart';
import 'package:yordamchi/core/i18n/fallback_localizations.dart';
import 'package:yordamchi/core/i18n/i18n.dart';
import 'package:yordamchi/core/storage.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/features/cart/cart_controller.dart';
import 'package:yordamchi/features/cart/cart_screen.dart';
import 'package:yordamchi/data/repositories/catalog_repo.dart';
import 'package:yordamchi/features/catalog/catalog_screen.dart';
import 'package:yordamchi/features/catalog/catalog_widgets.dart';
import 'package:yordamchi/features/catalog/product_pager.dart';
import 'package:yordamchi/features/catalog/product_screen.dart';
import 'package:yordamchi/features/catalog/promo_screen.dart';
import 'package:yordamchi/features/catalog/section_screen.dart';

Product product(String id, {bool weighted = false, int? discount, bool inStock = true}) => Product.fromJson({
      'id': id,
      'slug': 'slug-$id',
      'name': 'Очень длинное название товара $id для проверки переноса строк',
      'price': 1234.5,
      'oldPrice': discount == null ? null : 1499.9,
      'discountPercent': discount,
      'unit': weighted ? 'KG' : 'PCS',
      'isWeighted': weighted,
      'inStock': inStock,
    });

class _FixedPager extends ProductPager {
  _FixedPager(super.query);

  @override
  Future<PagedProducts> build() async => const PagedProducts(items: [], page: 1, pages: 1, total: 7);
}

void main() {
  late Dictionaries dicts;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    dicts = await Dictionaries.load();
  });

  Future<ProviderContainer> pump(WidgetTester tester, Widget Function() child, {String lang = 'ru', List<dynamic> extra = const []}) async {
    SharedPreferences.setMockInitialValues({'ydm.locale': lang});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    final container = ProviderContainer(overrides: [
      ...extra.cast(),
      sharedPreferencesProvider.overrideWithValue(prefs),
      sessionStoreProvider.overrideWithValue(SessionStore(prefs)),
      dictionariesProvider.overrideWithValue(dicts),
    ]);
    addTearDown(container.dispose);
    final l = AppLang.fromCode(lang);
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: l.locale,
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        builder: (context, c) => TranslatorScope(translator: dicts.translator(l), lang: l, child: c!),
        home: Scaffold(body: child()),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    return container;
  }

  testWidgets('product grid at 360px: add → stepper, no overflow', (tester) async {
    final products = [
      product('a', discount: 18),
      product('b', weighted: true),
      product('c', inStock: false),
      product('d'),
    ];
    final c = await pump(tester, () => CustomScrollView(slivers: [ProductSliverGrid(products: products)]));
    expect(tester.takeException(), isNull);
    expect(find.text('В корзину'), findsNWidgets(4));
    expect(find.text('−18%'), findsOneWidget);
    expect(find.text('Нет в наличии'), findsOneWidget);

    // Тестовый шрифт (квадратные глифы) шире реального — проверяем штучный товар; весовая математика — в shop_cart_test.
    await tester.tap(find.text('В корзину').last);
    await tester.pump(const Duration(milliseconds: 300));
    expect(c.read(cartCountProvider), 1);
    expect(c.read(cartQtyProvider('d')), 1);
    expect(find.text('шт'), findsOneWidget);
    expect(find.text('В корзину'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('cart screen renders lines and summary in tg at 360px', (tester) async {
    final c = await pump(tester, () => const CartScreen(), lang: 'tg');
    expect(find.text('Сабад холӣ аст'), findsOneWidget);

    c.read(cartProvider.notifier)
      ..add(product('a', discount: 18), 2)
      ..add(product('b', weighted: true), 1.5);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.byType(CartLineTile), findsNWidgets(2));
    expect(find.text('1,5'), findsOneWidget);
    expect(find.text('Фармоиш додан'), findsOneWidget);
  });

  testWidgets('root categories: one row, expands to the 2-column grid, no overflow in tg', (tester) async {
    final cats = [
      for (var i = 0; i < 8; i++)
        Category.fromJson({'id': 'c$i', 'slug': 's$i', 'name': 'Мева ва сабзавоти тару тоза $i', 'productCount': i + 1, 'isActive': true}),
    ];
    await pump(
      tester,
      () => const SingleChildScrollView(child: RootCategories()),
      lang: 'tg',
      extra: [categoriesProvider.overrideWith((ref) async => cats)],
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('categories-strip')), findsOneWidget);
    expect(tester.getSize(find.byType(RootCategories)).height, lessThan(140));

    final tg = dicts.translator(AppLang.tg);
    await tester.tap(find.text(tg.t('app.shop.showAllCategories', {'count': 8})));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Мева ва сабзавоти'), findsNWidgets(8));
    expect(find.byKey(const ValueKey('categories-strip')), findsNothing);
    expect(find.text(tg.t('app.shop.showLessCategories')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('filters: one row, sheet applies sort, stock and price at 360px in tg', (tester) async {
    var filters = const CatalogFilters();
    await pump(
      tester,
      () => StatefulBuilder(
        builder: (_, set) => FilterBar(
          filters: filters,
          query: filters.toQuery(),
          onChanged: (f) => set(() => filters = f),
        ),
      ),
      lang: 'tg',
      extra: [productPagerProvider.overrideWith2((q) => _FixedPager(q))],
    );
    await tester.pump(const Duration(milliseconds: 100));
    final tg = dicts.translator(AppLang.tg);
    expect(find.text(tg.t('catalog.found', {'count': 7})), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('catalog-filters')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('filters-reset')), findsNothing);
    await tester.tap(find.text(tg.t('catalog.sortPriceAsc')));
    await tester.tap(find.text(tg.t('catalog.onlyInStock')));
    await tester.enterText(find.byKey(const ValueKey('catalog.priceTo')), '12,5');
    await tester.tap(find.byKey(const ValueKey('filters-apply')));
    await tester.pumpAndSettle();
    expect((filters.sort, filters.inStock, filters.promo, filters.minPrice, filters.maxPrice), ('price_asc', true, false, null, 12.5));
    expect(find.text('3'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('catalog-filters')));
    await tester.pumpAndSettle();
    expect(find.text('12,5'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('filters-reset')));
    await tester.pumpAndSettle();
    expect(filters.activeCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('promo screen renders product and category promos in tg at 360px', (tester) async {
    final promos = [
      PromoItem.fromJson({
        'id': 'pr1',
        'title': 'Тахфиф ба шир',
        'target': 'PRODUCT',
        'discountType': 'PERCENT',
        'discountValue': 15,
        'endsAt': '2026-11-30T18:59:00Z',
        'product': {
          'id': 'p1',
          'slug': 'milk',
          'name': 'Шир 3,2%',
          'price': 12,
          'unit': 'PCS',
          'isWeighted': false,
          'inStock': true,
        },
      }),
      PromoItem.fromJson({
        'id': 'pr2',
        'title': 'Мева ва сабзавот',
        'target': 'CATEGORY',
        'discountType': 'FIXED',
        'discountValue': 5,
        'endsAt': '2026-12-10T10:00:00Z',
        'category': {'id': 'c1', 'slug': 'fruits', 'name': 'Мева ва сабзавот'},
      }),
    ];
    await pump(
      tester,
      () => const PromoScreen(),
      lang: 'tg',
      extra: [promotionsProvider.overrideWith((ref) async => promos)],
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Тахфиф ба шир'), findsOneWidget);
    expect(find.text('−15%'), findsOneWidget);
    expect(find.text('то 30 ноябр'), findsOneWidget);
    expect(find.text('то 10 декабр'), findsOneWidget);
  });

  testWidgets('product screen displays brand when present', (tester) async {
    final p = Product.fromJson({
      'id': 'p1',
      'slug': 'milk-1l',
      'name': 'Молоко 3,2% 1 л',
      'brand': 'Шири Душанбе',
      'price': 14.5,
      'unit': 'PCS',
      'isWeighted': false,
      'inStock': true,
    });
    await pump(
      tester,
      () => const ProductScreen(slug: 'milk-1l'),
      lang: 'ru',
      extra: [productProvider('milk-1l').overrideWith((ref) async => p)],
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Бренд: Шири Душанбе'), findsOneWidget);
  });

  testWidgets('section screen shows request-soon state for unknown REQUEST form in tg at 360px', (tester) async {
    final detail = SectionDetail.fromJson({
      'id': 's4',
      'slug': 'future',
      'name': 'Расонидани ҳуҷҷат',
      'subtitle': 'Ба наздикӣ кушода мешавад',
      'icon': 'package',
      'kind': 'REQUEST',
      'form': 'OTHER',
      'categories': [],
    });
    await pump(
      tester,
      () => const SectionScreen(slug: 'future'),
      lang: 'tg',
      extra: [sectionProvider('future').overrideWith((ref) async => detail)],
    );
    await tester.pumpAndSettle();
    final tg = dicts.translator(AppLang.tg);
    expect(tester.takeException(), isNull);
    expect(find.text(tg.t('section.soonTitle')), findsOneWidget);
    expect(find.text(tg.t('section.toHome')), findsOneWidget);
  });

  testWidgets('cart groups items by sections and validates checkout form', (tester) async {
    final sections = [
      AppSection.fromJson({'id': 's1', 'slug': 'produkty', 'name': 'Продукты', 'icon': 'shopping-basket', 'kind': 'GOODS', 'truckDelivery': false}),
      AppSection.fromJson({'id': 's2', 'slug': 'stroy', 'name': 'Стройматериалы', 'icon': 'brick-wall', 'kind': 'GOODS', 'truckDelivery': true}),
    ];
    final pFood = Product.fromJson({
      'id': 'f1',
      'slug': 'milk',
      'name': 'Молоко',
      'price': 14,
      'unit': 'PCS',
      'isWeighted': false,
      'inStock': true,
      'sectionId': 's1',
      'section': {'id': 's1', 'slug': 'produkty', 'name': 'Продукты', 'kind': 'GOODS', 'truckDelivery': false},
    });
    final pStroy = Product.fromJson({
      'id': 'st1',
      'slug': 'cement',
      'name': 'Цемент М400 50 кг',
      'price': 55,
      'unit': 'BAG',
      'isWeighted': false,
      'inStock': true,
      'sectionId': 's2',
      'section': {'id': 's2', 'slug': 'stroy', 'name': 'Стройматериалы', 'kind': 'GOODS', 'truckDelivery': true},
    });
    final c = await pump(
      tester,
      () => const CartScreen(),
      lang: 'ru',
      extra: [sectionsProvider.overrideWith((ref) async => sections)],
    );
    c.read(cartProvider.notifier)
      ..add(pFood, 1)
      ..add(pStroy, 2);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Продукты'), findsOneWidget);
    expect(find.text('Стройматериалы'), findsOneWidget);
    expect(find.text('меш.'), findsOneWidget);
    expect(find.text('Грузовая доставка'), findsOneWidget);
    expect(find.text('посчитает оператор'), findsOneWidget);

    expect(
      validateCartCheckout(name: 'А', phone: '+992 90 12', address: 'ул', errName: 'N', errPhone: 'P', errAddress: 'A'),
      {'name': 'N', 'phone': 'P', 'address': 'A'},
    );
    expect(
      validateCartCheckout(name: 'Али', phone: '+992 90 123 45 67', address: 'ул. Рудаки 10', errName: 'N', errPhone: 'P', errAddress: 'A'),
      isEmpty,
    );
  });
}
