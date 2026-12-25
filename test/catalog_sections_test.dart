import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/catalog/catalog_screen.dart';
import 'package:yordamchi/features/catalog/product_pager.dart';
import 'package:yordamchi/features/catalog/section_screen.dart';
import 'package:yordamchi/features/catalog/section_tiles.dart';
import 'package:yordamchi/shared/widgets/widgets.dart';

import 'account_test_utils.dart';

const _icons = ['shopping-basket', 'brick-wall', 'wrench', 'map-pin'];
const _slugs = ['produkty', 'stroymaterialy', 'uslugi', 'pomosh-s-adresom'];
const _ru = ['Продукты', 'Стройматериалы', 'Услуги', 'Помощь с адресом'];
const _tg = ['Озуқаворӣ', 'Маводи сохтмонӣ', 'Хизматрасонӣ', 'Ёрӣ бо суроға'];

List<AppSection> _sections(List<String> names) => [
  for (var i = 0; i < 4; i++)
    AppSection.fromJson({'id': '$i', 'slug': _slugs[i], 'name': names[i], 'subtitle': 'Подпись $i', 'icon': _icons[i], 'kind': i < 2 ? 'GOODS' : 'REQUEST'}),
];

final _cats = [
  for (var i = 0; i < 4; i++) Category.fromJson({'id': 'c$i', 'slug': 'c$i', 'name': 'Категория $i', 'productCount': 3, 'isActive': true}),
];

class _Pager extends ProductPager {
  _Pager(super.query);

  @override
  Future<PagedProducts> build() async => const PagedProducts(items: [], page: 1, pages: 1, total: 0);
}

/// Разные размеры плиток с этими названиями (одинаковые плитки → один размер).
Set<Size> _heights(WidgetTester tester, List<String> names) => {
  for (final n in names) tester.getSize(find.ancestor(of: find.text(n), matching: find.byType(AppCard)).first),
};

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final inter = FontLoader('Inter');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      inter.addFont(rootBundle.load('assets/fonts/Inter-$w.ttf'));
    }
    await inter.load();
  });

  Future<void> pump(WidgetTester tester, {required double width, String lang = 'ru', required Future<List<AppSection>> Function() sections}) async {
    final env = (await tester.runAsync(() => TestEnv.create(lang: lang)))!;
    tester.view.physicalSize = Size(width * 2, 780 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      env.app(
        const SizedBox.shrink(),
        router: GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const CatalogScreen()),
            GoRoute(path: '/section/:slug', builder: (_, s) => Scaffold(body: Text('section-${s.pathParameters['slug']}'))),
          ],
        ),
        overrides: [
          sectionsProvider.overrideWith((ref) => sections()),
          categoriesProvider.overrideWith((ref) async => _cats),
          productPagerProvider.overrideWith2(_Pager.new),
        ],
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
  }

  for (final (width, lang) in [(320.0, 'ru'), (360.0, 'ru'), (320.0, 'tg'), (360.0, 'tg')]) {
    testWidgets('catalog shows the four sections as main tiles: $lang $width', (tester) async {
      final names = lang == 'ru' ? _ru : _tg;
      await pump(tester, width: width, lang: lang, sections: () async => _sections(names));
      expect(tester.takeException(), isNull);
      for (final n in names) {
        expect(find.text(n), findsOneWidget);
      }
      expect(find.text('Подпись 0'), findsNothing);
      expect(find.byType(RootCategories), findsNothing);
      // одно слово — одна строка: «Стройматериалы» не рвётся посреди слова
      for (final n in names.where((n) => !n.contains(' '))) {
        final p = tester.renderObject<RenderParagraph>(find.text(n));
        expect(p.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: n.length)).map((b) => b.top).toSet(), hasLength(1), reason: n);
      }
      expect(_heights(tester, names), hasLength(1), reason: 'все четыре плитки одной высоты');
      // плитки низкие: фильтры и товары остаются на первом экране
      expect(tester.getSize(find.byType(CatalogSections)).height, lessThan(245));
    });
  }

  for (final compact in [true, false]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('tiles are equal with long and short texts (compact: $compact, text x$scale)', (tester) async {
        final env = (await tester.runAsync(TestEnv.create))!;
        useNarrowPhone(tester);
        final sections = [
          for (final (i, s) in _sections(_ru).indexed)
            AppSection.fromJson({'id': s.id, 'slug': s.slug, 'name': s.name, 'icon': s.icon, 'kind': 'GOODS', 'subtitle': i == 0 ? 'Еда' : 'Где я? Как найти место — бесплатно'}),
        ];
        await tester.pumpWidget(
          env.app(
            MediaQuery(
              data: MediaQueryData(size: const Size(360, 1000), textScaler: TextScaler.linear(scale)),
              child: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: SectionTiles(sections: sections, compact: compact))),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
        expect(_heights(tester, _ru), hasLength(1));
      });
    }
  }

  testWidgets('every tile opens its own section', (tester) async {
    for (var i = 0; i < 4; i++) {
      await pump(tester, width: 360, sections: () async => _sections(_ru));
      await tester.tap(find.text(_ru[i]));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('section-${_slugs[i]}'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('no sections or a failed request: categories stay available', (tester) async {
    await pump(tester, width: 360, sections: () async => const []);
    expect(find.text('Категория 0'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await pump(tester, width: 360, sections: () async => throw Exception('net'));
    expect(find.text('Категория 0'), findsOneWidget);
  });

  for (final (kind, form) in [('GOODS', null), ('REQUEST', 'SERVICE'), ('REQUEST', 'ADDRESS'), ('REQUEST', null)]) {
    testWidgets('section page: the name is only in the app bar ($kind $form)', (tester) async {
      final env = (await tester.runAsync(TestEnv.create))!;
      useNarrowPhone(tester, height: 780);
      final section = SectionDetail.fromJson({
        'id': 's', 'slug': 's', 'name': 'Раздел', 'subtitle': 'Подпись раздела', 'icon': 'brick-wall',
        'kind': kind, 'form': form, 'truckDelivery': kind == 'GOODS', 'categories': const [],
      });
      await tester.pumpWidget(
        env.app(
          const SectionScreen(slug: 's'),
          overrides: [
            sectionProvider.overrideWith((ref, _) async => section),
            productPagerProvider.overrideWith2(_Pager.new),
          ],
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Раздел'), findsOneWidget);
      expect(find.descendant(of: find.byType(AppBar), matching: find.text('Раздел')), findsOneWidget);
      expect(find.text('Подпись раздела'), findsNothing);
      if (kind == 'GOODS') expect(find.byType(InfoBox), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
