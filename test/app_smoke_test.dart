import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yordamchi/app.dart';
import 'package:yordamchi/core/api/session.dart';
import 'package:yordamchi/core/i18n/i18n.dart';
import 'package:yordamchi/core/storage.dart';

void main() {
  testWidgets('app boots with tabs in tg and switches tabs', (tester) async {
    SharedPreferences.setMockInitialValues({'ydm.locale': 'tg'});
    final prefs = await SharedPreferences.getInstance();
    final dicts = await Dictionaries.load();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          sessionStoreProvider.overrideWithValue(SessionStore(prefs)),
          dictionariesProvider.overrideWithValue(dicts),
        ],
        child: const YordamchiApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Чат'), findsOneWidget);
    expect(find.text('Варақа'), findsOneWidget);
    expect(find.text('Сабад'), findsOneWidget);
    await tester.tap(find.text('Профил'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // «Назад» на корне вкладки не сворачивает приложение, а возвращает на «Главную».
    await tester.tap(find.text('Сабад'));
    await tester.pumpAndSettle();
    final router = tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig! as GoRouter;
    expect(router.routerDelegate.currentConfiguration.uri.path, '/cart');
    final handled = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(handled, isTrue); // true = приложение не закрылось
    expect(router.routerDelegate.currentConfiguration.uri.path, '/');
  });
}
