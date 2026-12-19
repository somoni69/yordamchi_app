import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/i18n/fallback_localizations.dart';
import 'package:yordamchi/core/i18n/i18n.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/shared/widgets/widgets.dart';

void main() {
  Widget wrap(Widget child, {String lang = 'tg'}) {
    final dicts = Dictionaries(ru: const {}, tg: const {});
    final l = AppLang.fromCode(lang);
    return MaterialApp(
      locale: l.locale,
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (context, c) => TranslatorScope(translator: dicts.translator(l), lang: l, child: c!),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );
  }

  testWidgets('confirm opens as a bottom sheet: confirm -> true, cancel -> false', (tester) async {
    bool? result;
    await tester.pumpWidget(
      wrap(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                result = await showConfirmDialog(context, title: 'Очистить корзину?', confirmLabel: 'Очистить', cancelLabel: 'Отмена'),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(result, isFalse);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Очистить'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stepper trash removes the item and does not open the card under it', (tester) async {
    var opened = 0;
    var removed = 0;
    var inCart = true;
    await tester.pumpWidget(
      wrap(
        StatefulBuilder(
          builder: (context, setState) => InkWell(
            onTap: () => opened++,
            child: SizedBox(
              width: 220,
              height: 120,
              child: Center(
                child: inCart
                    ? QuantityStepper(
                        value: 1,
                        onChanged: (_) {},
                        onRemove: () => setState(() {
                          removed++;
                          inCart = false;
                        }),
                      )
                    : const Text('add'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(LucideIcons.trash2));
    await tester.pumpAndSettle();
    expect(removed, 1);
    expect(opened, 0); // раньше удаление шло по касанию, и отпускание открывало товар
    expect(find.text('add'), findsOneWidget);
  });

  testWidgets('shared widgets render under tg locale (Material falls back to ru)', (tester) async {
    final product = Product.fromJson({
      'id': 'p1',
      'slug': 'apple',
      'name': 'Яблоки',
      'price': 12.5,
      'oldPrice': 15,
      'discountPercent': 17,
      'unit': 'KG',
      'isWeighted': true,
      'inStock': true,
    });
    await tester.pumpWidget(
      wrap(
        Column(
          children: [
            const AppButton(label: 'OK', onPressed: null),
            AppButton(label: 'Go', onPressed: () {}, variant: AppButtonVariant.accent, icon: Icons.add, loading: true),
            const AppTextField(label: 'L', hint: 'h', error: 'e'),
            const StatusBadge(status: OrderStatus.awaitingClient),
            const ItemStatusBadge(status: ItemStatus.removed),
            QuantityStepper(value: 1.5, step: 0.5, min: 0.5, suffix: 'кг', onChanged: (_) {}, onRemove: () {}),
            SizedBox(
              width: 180,
              child: ProductCard(product: product, onAdd: () {}),
            ),
            SizedBox(
              width: 180,
              child: ProductCard(product: product, quantity: 1, onQuantityChanged: (_) {}),
            ),
            OrderTimeline(
              steps: [
                TimelineStep.fromJson({'status': 'LIST_RECEIVED', 'at': '2026-12-05T09:30:00Z', 'done': true, 'current': false}),
                TimelineStep.fromJson({'status': 'PICKING', 'done': false, 'current': true}),
                TimelineStep.fromJson({'status': 'DELIVERED', 'done': false, 'current': false}),
              ],
            ),
            const AtlasBand(),
            const BrandLockup(),
            const EmptyState(icon: Icons.inbox, title: 'Empty', text: 'Nothing'),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.text('1,5'), findsOneWidget);
    expect(MaterialLocalizations.of(tester.element(find.byType(Scaffold))), isNotNull);
  });
}
