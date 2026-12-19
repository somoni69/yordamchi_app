import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/theme/app_theme.dart';
import 'package:yordamchi/shared/widgets/icon3d.dart';
import 'package:yordamchi/shared/widgets/liquid_glass_bottom_bar.dart';

import 'account_test_utils.dart';

List<LiquidGlassNavItem> _items({int chatBadge = 0, int cartBadge = 0}) => [
  LiquidGlassNavItem(icon: Art.chat, label: 'Чат', badgeCount: chatBadge),
  const LiquidGlassNavItem(icon: Art.note, label: 'Варақа'),
  const LiquidGlassNavItem(icon: Art.grid, label: 'Феҳрист'),
  LiquidGlassNavItem(icon: Art.basket, label: 'Сабад', badgeCount: cartBadge),
  const LiquidGlassNavItem(icon: Art.user, label: 'Профил'),
];

void main() {
  testWidgets('LiquidGlassBottomBar renders 5 tabs in tg at 360px with single Text per label and badges', (tester) async {
    useNarrowPhone(tester, height: 800);
    final env = await TestEnv.create(lang: 'tg');
    var selected = 0;

    await tester.pumpWidget(
      env.app(
        StatefulBuilder(
          builder: (context, setState) => Scaffold(
            extendBody: true,
            body: const SizedBox.expand(),
            bottomNavigationBar: LiquidGlassBottomBar(
              currentIndex: selected,
              onTap: (i) => setState(() => selected = i),
              items: _items(chatBadge: 3, cartBadge: 12),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(LiquidGlassBottomBar.lensKey), findsOneWidget);
    expect(find.byKey(LiquidGlassBottomBar.restingPillKey), findsOneWidget);

    // Ровно одна копия Text на вкладку (внутри линзы подпись рисуется через RichText).
    for (final label in ['Чат', 'Варақа', 'Феҳрист', 'Сабад', 'Профил']) {
      expect(find.text(label), findsOneWidget);
    }

    // Тап переключает вкладку и запускает пружинную линзу.
    await tester.tap(find.text('Феҳрист'));
    await tester.pump(const Duration(milliseconds: 60));
    expect(selected, 2);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('LiquidGlassBottomBar supports horizontal drag scrubbing with deferred switch', (tester) async {
    useNarrowPhone(tester, height: 800);
    final env = await TestEnv.create(lang: 'ru');
    final taps = <int>[];
    var selected = 0;

    await tester.pumpWidget(
      env.app(
        StatefulBuilder(
          builder: (context, setState) => Scaffold(
            extendBody: true,
            body: const SizedBox.expand(),
            bottomNavigationBar: LiquidGlassBottomBar(
              currentIndex: selected,
              onTap: (i) {
                taps.add(i);
                setState(() => selected = i);
              },
              items: const [
                LiquidGlassNavItem(icon: Art.chat, label: 'Чат'),
                LiquidGlassNavItem(icon: Art.note, label: 'Бланк'),
                LiquidGlassNavItem(icon: Art.grid, label: 'Каталог'),
                LiquidGlassNavItem(icon: Art.basket, label: 'Корзина'),
                LiquidGlassNavItem(icon: Art.user, label: 'Профиль'),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final barBox = tester.getRect(find.byType(LiquidGlassBottomBar));
    final start = Offset(barBox.left + 32, barBox.center.dy);
    final end = Offset(barBox.right - 32, barBox.center.dy);
    final gesture = await tester.startGesture(start);
    const steps = 10;
    final step = (end - start) / steps.toDouble();
    for (var i = 0; i < steps; i++) {
      await gesture.moveBy(step);
      await tester.pump(const Duration(milliseconds: 16));
    }
    // Во время перетаскивания вкладка ещё не переключается.
    expect(taps, isEmpty);
    expect(selected, 0);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(selected, 4);
    expect(taps, [4]);
  });

  testWidgets('LiquidGlassBottomBar falls back to solid surface in highContrast and skips spring when disableAnimations', (tester) async {
    useNarrowPhone(tester, height: 800);
    final env = await TestEnv.create(lang: 'ru');
    var selected = 0;

    await tester.pumpWidget(
      env.app(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 800),
            highContrast: true,
            disableAnimations: true,
          ),
          child: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              extendBody: true,
              body: const SizedBox.expand(),
              bottomNavigationBar: LiquidGlassBottomBar(
                currentIndex: selected,
                onTap: (i) => setState(() => selected = i),
                items: _items(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final lensBox = tester.widget<DecoratedBox>(find.byKey(LiquidGlassBottomBar.lensKey));
    final lensDeco = lensBox.decoration as BoxDecoration;
    expect(lensDeco.boxShadow, isNull);

    // Сплошная поверхность капсулы без прозрачности.
    final solidSurface = find.byWidgetPredicate(
      (w) => w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).color == AppColors.surface,
    );
    expect(solidSurface, findsWidgets);

    await tester.tap(find.text('Сабад'));
    await tester.pump();
    expect(selected, 3);
  });
}
