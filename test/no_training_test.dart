import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/theme/app_theme.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/features/chat/chat_screen.dart';
import 'package:yordamchi/features/orders/order_widgets.dart';
import 'package:yordamchi/features/selection/selection_item_card.dart';
import 'package:yordamchi/shared/widgets/order_timeline.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/data/repositories/chat_repo.dart';

import 'account_test_utils.dart';

void main() {
  testWidgets('HomeScreen shows a new visitor 3-step HowItWorks with delivery fee in ru and tg at 360px', (tester) async {
    for (final lang in ['ru', 'tg']) {
      useNarrowPhone(tester, height: 900);
      final env = await TestEnv.create(lang: lang);
      final state = ChatState.fromJson({
        'started': false,
        'messages': [],
        'work': {'isOpen': true},
      });
      await tester.pumpWidget(
        env.homeApp(
          overrides: [
            chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, state)),
            chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('home-how-it-works')), findsOneWidget);
      if (lang == 'ru') {
        expect(find.text('Как это работает'), findsOneWidget);
        expect(find.text('Напишите, что купить'), findsOneWidget);
        expect(find.text('Оператор пришлёт товары с фото и ценами'), findsOneWidget);
        expect(find.text('Подтвердите — курьер привезёт'), findsOneWidget);
        expect(find.textContaining('оплата при получении'), findsOneWidget);
        expect(find.text('Что вам привезти?'), findsOneWidget);
        expect(find.text('Отправить'), findsOneWidget);
      } else {
        expect(find.text('Чӣ тавр кор мекунад'), findsOneWidget);
        expect(find.text('Нависед, чӣ харидан лозим'), findsOneWidget);
        expect(find.text('Оператор молҳоро бо акс ва нарх мефиристад'), findsOneWidget);
        expect(find.text('Тасдиқ кунед — курйер меорад'), findsOneWidget);
        expect(find.textContaining('пардохт ҳангоми гирифтан'), findsOneWidget);
        expect(find.text('Ба шумо чӣ биёрем?'), findsOneWidget);
        expect(find.text('Фиристодан'), findsOneWidget);
      }
    }
  });

  testWidgets('ChatScreen shows closeHint only under the last autoreply with orderId', (tester) async {
    useNarrowPhone(tester, height: 900);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    final state = ChatState.fromJson({
      'started': true,
      'conversationId': 'cv1',
      'messages': [
        {
          'id': 'm1',
          'conversationId': 'cv1',
          'direction': 'IN',
          'author': 'CUSTOMER',
          'text': 'шир 2, нон',
          'createdAt': '2026-12-21T06:00:00.000Z',
        },
        {
          'id': 'm2',
          'conversationId': 'cv1',
          'direction': 'OUT',
          'author': 'BOT',
          'text': 'Рӯйхат қабул шуд!',
          'orderId': 'o1',
          'meta': {'kind': 'autoreply', 'orderId': 'o1'},
          'createdAt': '2026-12-21T06:00:01.000Z',
        },
      ],
      'work': {'isOpen': true},
    });
    await tester.pumpWidget(
      env.app(
        const ChatScreen(isRootTab: true),
        overrides: [
          chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, state)),
          chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('chat-close-hint')), findsOneWidget);
    expect(find.text('Барномаро пӯшидан мумкин: ҷавоб ба ин ҷо меояд.'), findsOneWidget);
    expect(find.text('Ин рӯйхати харид аст'), findsNothing);
    expect(find.text('Рӯйхат навиштан'), findsOneWidget);
    expect(find.text('Масалан: шир 2, нон'), findsOneWidget);
  });

  testWidgets('OrderTimeline groups 7 API statuses into 5 steps and checks delivered step when finished', (tester) async {
    useNarrowPhone(tester, height: 900);
    final env = await TestEnv.create(lang: 'tg');
    final steps = [
      TimelineStep.fromJson({'status': 'LIST_RECEIVED', 'at': '2026-12-21T05:00:00Z', 'done': true, 'current': false}),
      TimelineStep.fromJson({'status': 'PICKING', 'done': true, 'current': false}),
      TimelineStep.fromJson({'status': 'AWAITING_CLIENT', 'at': '2026-12-21T05:10:00Z', 'done': true, 'current': false}),
      TimelineStep.fromJson({'status': 'CONFIRMED', 'at': '2026-12-21T05:12:00Z', 'done': true, 'current': false}),
      TimelineStep.fromJson({'status': 'ASSEMBLING', 'done': true, 'current': false}),
      TimelineStep.fromJson({'status': 'WITH_COURIER', 'at': '2026-12-21T05:30:00Z', 'done': true, 'current': false}),
      TimelineStep.fromJson({'status': 'DELIVERED', 'at': '2026-12-21T06:00:00Z', 'done': true, 'current': true}),
    ];

    await tester.pumpWidget(
      env.app(
        Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: OrderTimeline(steps: steps, finished: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // Шаги — одной строкой, на экране назван только текущий; остальные — для чтения с экрана.
    for (final step in ['Молҳоро интихоб мекунем', 'Тасдиқи шуморо интизорем', 'Халтаро ҷамъ мекунем', 'Курйер дар роҳ аст', 'Расонида шуд']) {
      expect(find.bySemanticsLabel(RegExp('^$step')), findsOneWidget);
    }
    expect(find.text('Молҳоро интихоб мекунем'), findsNothing);
    expect(find.text('Расонида шуд · 11:00'), findsOneWidget);
    // Номер «5» заменён галочкой у доставленного заказа.
    expect(find.text('5'), findsNothing);
  });

  testWidgets('Client list text uses regular Inter font in ListTextNote, SelectionItemCard and NotFoundBlock', (tester) async {
    useNarrowPhone(tester, height: 1200);
    final env = await TestEnv.create(lang: 'ru');
    final item = OrderItem.fromJson({
      'id': 'i1',
      'position': 1,
      'sourceLine': 'молоко 2',
      'name': 'Молоко 1 л',
      'unit': 'PCS',
      'isWeighted': false,
      'price': 12,
      'quantity': 2,
      'lineTotal': 24,
      'status': 'FOUND',
    });
    final nf = OrderItem.fromJson({
      'id': 'i2',
      'position': 2,
      'sourceLine': 'творог домашний',
      'unit': 'PCS',
      'isWeighted': false,
      'price': 0,
      'quantity': 1,
      'lineTotal': 0,
      'status': 'NOT_FOUND',
    });

    await tester.pumpWidget(
      env.app(
        Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const ListTextNote(text: 'молоко 2\nхлеб'),
                const SizedBox(height: 12),
                SelectionItemCard(item: item),
                const SizedBox(height: 12),
                NotFoundBlock(items: [nf]),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final noteText = tester.widget<SelectableText>(
      find.descendant(of: find.byType(ListTextNote), matching: find.byType(SelectableText)),
    );
    expect(noteText.style?.fontFamily, kFontFamily);
    expect(noteText.style?.fontSize, 16);

    final srcText = tester.widget<Text>(find.text('Вы написали: молоко 2'));
    expect(srcText.style?.fontFamily, kFontFamily);
    expect(srcText.style?.fontSize, 14);

    final nfText = tester.widget<Text>(find.text('творог домашний'));
    expect(nfText.style?.fontFamily, kFontFamily);
    expect(nfText.style?.fontSize, 14);
    expect(nfText.style?.fontWeight, FontWeight.w500);
  });

  testWidgets('Client dictionaries have no leftover "подборка" or "одобрить"', (tester) async {
    final env = await TestEnv.create();
    final dicts = env.dicts;
    final ruBad = <String>[];
    final tgBad = <String>[];
    void walk(Map<String, dynamic> map, String prefix, RegExp re, List<String> out) {
      for (final e in map.entries) {
        final key = prefix.isEmpty ? e.key : '$prefix.${e.key}';
        // Скрытый ключ chat.asList оставлен в json только для совместимости, в UI не используется.
        final v = e.value;
        if (v is Map<String, dynamic>) {
          walk(v, key, re, out);
        } else if (v is String && re.hasMatch(v)) {
          out.add('$key: $v');
        }
      }
    }

    walk(dicts.ru, '', RegExp(r'подборк|(?:^|[^\p{L}])одобр', caseSensitive: false, unicode: true), ruBad);
    // В таджикском «интихоб» как глагол («выбрать») допустимо — ловим только существительное вместо «заказ».
    walk(
      dicts.tg,
      '',
      RegExp(r'интихоб(?!\s+(?:кунед|кард|намоед|мекунам|мекунад|мекунем|мекунед|мешавад|шуданд|аз\s+галерея))', caseSensitive: false),
      tgBad,
    );

    expect(ruBad, isEmpty, reason: 'Found old ru wording:\n${ruBad.join('\n')}');
    expect(tgBad, isEmpty, reason: 'Found old tg wording:\n${tgBad.join('\n')}');
  });
}
