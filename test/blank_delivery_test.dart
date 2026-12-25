import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/home/home_screen.dart';
import 'package:yordamchi/features/orders/orders_providers.dart';

import 'account_test_utils.dart';

/// Блок «куда и кому» на «Бланке»: низкий, телефон виден целиком, нажимается весь.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final inter = FontLoader('Inter');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      inter.addFont(rootBundle.load('assets/fonts/Inter-$w.ttf'));
    }
    await inter.load();
  });

  for (final lang in ['ru', 'tg']) {
    testWidgets('delivery block takes two lines and opens the sheet at 360px ($lang)', (tester) async {
      useNarrowPhone(tester, height: 820);
      final env = await TestEnv.create(
        lang: lang,
        session: true,
        profile: CustomerProfile.fromJson({
          ...sampleCustomer,
          'name': 'Somoni',
          'onboarded': true,
          'addresses': [
            {'id': 'a1', 'label': 'Дом', 'text': 'Рудаки 69', 'isDefault': true},
          ],
        }),
      );
      await tester.pumpWidget(
        env.homeApp(
          overrides: [
            myOrdersProvider.overrideWith((ref) async => const []),
            chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, const ChatState(started: true))),
            chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final block = find.byKey(const ValueKey('list-note-delivery'));
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(tester.getSize(block).height, lessThanOrEqualTo(52));
      final who = find.descendant(of: block, matching: find.text('Somoni · +992 90 123 45 67'));
      expect(tester.renderObject<RenderParagraph>(who).didExceedMaxLines, isFalse);
      await tester.tap(block);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
    });
  }
}
