import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/core/theme/app_theme.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/chat/chat_widgets.dart';
import 'package:yordamchi/features/orders/order_screen.dart';
import 'package:yordamchi/shared/widgets/toast.dart';

import 'account_test_utils.dart';

/// 10-я проверка (25.12.2026): сайт не менялся, но сервер шлёт клиенту новые сообщения — приложение их показывает.
class _Repo extends ListsRepo {
  _Repo(super.api, this.view);

  final OrderView view;

  @override
  Future<OrderView> order(String id) async => view;
}

const _edited =
    'Тағйирот дар фармоиши №7:\n• ин мол нест: Нони тандурӣ\n• гирифтем: Шир 2,5%, 1 л\n• илова кардем: Равғани зард, 200 г\n'
    '• миқдор: Картошка, 3 кг (буд 2 кг)\n• нарх: Себ, 14 сомонӣ (буд 12 сомонӣ)\nМаблағи нав: 120 сомонӣ.';

ChatMessage _status(String event, String text, {String author = 'BOT', Map<String, dynamic>? staff}) => ChatMessage.fromJson({
  'id': 'm', 'direction': 'OUT', 'author': author, 'text': text, 'staff': staff,
  'meta': {'kind': 'status', 'status': 'ASSEMBLING', 'event': event, 'orderId': 'o1', 'number': 7},
  'createdAt': '2026-12-25T05:00:00Z',
});

void main() {
  testWidgets('chat: changes in the order are shown whole (320px, tg); staff is signed as the server says', (tester) async {
    tester.view.physicalSize = const Size(640, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final env = await TestEnv.create(lang: 'tg');
    Future<void> open(ChatMessage m) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(env.app(Scaffold(body: SingleChildScrollView(child: ChatBubble(message: m)))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await open(_status('edited', _edited));
    expect(find.text(_edited), findsOneWidget);
    await open(_status('delayed', 'Расонидан дер мемонад, вақти навро хабар медиҳем'));
    expect(find.textContaining('дер мемонад'), findsOneWidget);
    for (final name in ['Оператор', 'Фаррух']) {
      await open(_status('', 'Салом', author: 'STAFF', staff: {'id': 's', 'name': name}));
      expect(find.text(name), findsOneWidget);
    }
  });

  testWidgets('another tab: a long message does not cover the screen and stays long enough to read', (tester) async {
    useNarrowPhone(tester);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light(), scaffoldMessengerKey: rootScaffoldMessengerKey, home: const Scaffold(body: SizedBox())),
    );
    showChatToast(_edited);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.getSize(find.text(_edited)).height, lessThan(120));
    await tester.pump(const Duration(seconds: 4));
    expect(find.text(_edited), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text(_edited), findsNothing);
  });

  testWidgets('order: back from the courier the old time is gone; the reason of cancelling is as the server translated it', (tester) async {
    useNarrowPhone(tester, height: 1500);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    Future<void> open(Map<String, dynamic> extra) async {
      final view = OrderView.fromJson({
        'id': 'o1', 'number': 7, 'token': 't', 'channel': 'IOS', 'source': 'LIST', 'lang': 'tg', 'items': const [], 'itemsTotal': 50, 'deliveryFee': 10,
        'total': 60, 'isOwner': true, 'deliverAt': null, 'deliverInMin': null, ...extra,
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        env.app(
          const OrderScreen(id: 'o1'),
          overrides: [
            listsRepoProvider.overrideWithValue(_Repo(ApiClient(env.store), view)),
            orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty()),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await open({'status': 'ASSEMBLING'});
    expect(find.textContaining('Каме дер мекунем'), findsNothing);
    expect(find.byKey(const ValueKey('delivery-time')), findsOneWidget);
    await open({'status': 'CANCELLED', 'cancelReason': 'Мизоҷ ҷавоб намедиҳад'});
    expect(find.textContaining('Мизоҷ ҷавоб намедиҳад'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
