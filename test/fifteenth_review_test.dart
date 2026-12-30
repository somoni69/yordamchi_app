import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/audio/voice_service.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/orders/orders_providers.dart';
import 'package:yordamchi/features/selection/product_chooser.dart';
import 'package:yordamchi/features/selection/selection_screen.dart';
import 'package:yordamchi/shared/widgets/widgets.dart';

import 'account_test_utils.dart';

/// 15-я проверка (30.12.2026): двойное нажатие ничего не ломает; после просьбы оператору экран — с начала.
class _SlowRecorder extends VoiceRecorderService {
  int starts = 0;

  @override
  Future<VoiceStartStatus> start() async {
    starts++;
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return VoiceStartStatus.started;
  }

  @override
  Future<String?> stop() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return 'no-such-dir/voice.m4a';
  }

  @override
  Future<void> cancel() async {}
}

class _Lists extends ListsRepo {
  _Lists(super.api);

  bool asked = false;

  @override
  Future<({int count, bool message})> countItems(String text) async => (count: 1, message: false);

  @override
  Future<OpenOrder?> openOrder() async => null;

  OrderView get _order => OrderView.fromJson({
    'id': 'o1', 'number': 7, 'token': 't1', 'channel': 'IOS', 'source': 'LIST', 'lang': 'ru',
    'status': asked ? 'PICKING' : 'AWAITING_CLIENT',
    'items': [
      for (var i = 0; i < 8; i++)
        {'id': 'i$i', 'name': 'Товар $i', 'quantity': 1, 'unit': 'PCS', 'price': 50, 'total': 50, 'status': 'FOUND'},
    ],
    'itemsTotal': 400, 'deliveryFee': 10, 'total': 410, 'isOwner': true, 'phone': '992901234567', 'address': 'Рудаки 10',
    'can': {'edit': true, 'confirm': true},
  });

  @override
  Future<OrderView> selection(String token) async => _order;

  @override
  Future<OrderView> askOperator(String token, String text) async {
    asked = true;
    return _order;
  }
}

class _Catalog extends CatalogRepo {
  _Catalog(super.api);

  @override
  Future<List<ProductLite>> suggest(String q) async => const [];
}

void main() {
  final verified = CustomerProfile.fromJson(sampleCustomer);
  final noChat = chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty());

  testWidgets('a second tap while the sheet is opening does not close it or press its buttons', (tester) async {
    useNarrowPhone(tester, height: 700);
    final env = await TestEnv.create();
    var pressed = 0;
    await tester.pumpWidget(
      env.app(
        Scaffold(
          body: Builder(
            builder: (context) => Align(
              alignment: Alignment.topCenter,
              child: AppButton(
                label: 'open',
                onPressed: () => showAppBottomSheet<void>(
                  context,
                  title: 'sheet',
                  builder: (_) => AppButton(label: 'inside', onPressed: () => pressed++),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final at = tester.getCenter(find.text('open'));
    await tester.tapAt(at);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tapAt(at); // уже по затемнению
    await tester.tap(find.text('inside'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('sheet'), findsOneWidget);
    expect(pressed, 0);

    // шторка на месте — всё работает как обычно
    await tester.tap(find.text('inside'));
    expect(pressed, 1);
    await tester.tapAt(at);
    await tester.pumpAndSettle();
    expect(find.text('sheet'), findsNothing);
  });

  testWidgets('list: two quick taps on "Голосом" start one record, two on "Отправить" open one sheet', (tester) async {
    useNarrowPhone(tester, height: 1400);
    final env = await TestEnv.create(session: true);
    final recorder = _SlowRecorder();
    await tester.pumpWidget(
      env.homeApp(
        overrides: [
          noChat,
          voiceRecorderProvider.overrideWithValue(recorder),
          listsRepoProvider.overrideWithValue(_Lists(ApiClient(env.store))),
          chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, const ChatState(started: false))),
          myOrdersProvider.overrideWith((ref) async => const []),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final mic = find.byKey(const ValueKey('list-note-voice'));
    await tester.ensureVisible(mic);
    await tester.tap(mic);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(mic, warnIfMissed: false);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(recorder.starts, 1);

    final send = find.byKey(const ValueKey('list-note-submit'));
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(send, warnIfMissed: false); // запись ещё сохраняется
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Напишите хотя бы один товар, приложите фото списка или скажите голосом'), findsNothing);
    expect(find.byType(AppBottomSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('check the order: after asking the operator the state is on the screen (360x640)', (tester) async {
    useNarrowPhone(tester, height: 640);
    final env = await TestEnv.create(profile: verified, session: true);
    await tester.pumpWidget(
      env.app(
        const SelectionScreen(token: 't1'),
        overrides: [
          noChat,
          listsRepoProvider.overrideWithValue(_Lists(ApiClient(env.store))),
          catalogRepoProvider.overrideWithValue(_Catalog(ApiClient(env.store))),
          chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, const ChatState(started: true))),
          myOrdersProvider.overrideWith((ref) async => const []),
          orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty()),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final add = find.text('Добавить товар');
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: find.byType(ProductChooser), matching: find.byType(TextField)), 'чай');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    final ask = find.byKey(const ValueKey('ask-operator'));
    await tester.ensureVisible(ask);
    await tester.tap(ask);
    await tester.pumpAndSettle();
    expect(find.byType(ProductChooser), findsNothing);
    expect(find.textContaining('Оператор обновляет заказ').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
