import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/api/session.dart';
import 'package:yordamchi/core/format/format.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/chat/chat_screen.dart';
import 'package:yordamchi/features/home/contact_draft.dart';
import 'package:yordamchi/features/home/contact_sheet.dart';
import 'package:yordamchi/features/orders/addition_sheet.dart';
import 'package:yordamchi/features/profile/addresses_screen.dart';
import 'package:yordamchi/features/selection/pending_quantities.dart';
import 'package:yordamchi/features/selection/selection_screen.dart';
import 'package:yordamchi/shared/widgets/widgets.dart';

import 'account_test_utils.dart';

/// 9-я проверка (24.12.2026, №99): количество не растёт само и сохраняется ровно то, что на экране.
/// Сервер в памяти: помнит количество, ответы можно задержать или сорвать.
class _Server extends ListsRepo {
  _Server(super.api);

  double quantity = 2;
  bool confirmed = false;
  final List<String> log = [];
  Completer<void>? hold;
  bool fail = false;

  OrderView get view => OrderView.fromJson({
    'id': 'o1', 'number': 77, 'token': 'tok', 'status': confirmed ? 'CONFIRMED' : 'AWAITING_CLIENT', 'channel': 'IOS', 'source': 'LIST', 'lang': 'ru',
    'items': [
      {'id': 'i1', 'position': 0, 'name': 'Молоко', 'productId': 'p', 'unit': 'PCS', 'price': 14.5, 'quantity': quantity, 'lineTotal': 14.5 * quantity, 'status': 'FOUND'},
    ],
    'itemsTotal': 14.5 * quantity, 'deliveryFee': 10, 'total': 14.5 * quantity + 10,
    'address': 'Рудаки 10', 'phone': '+992901234567', 'isOwner': true, 'can': {'confirm': true, 'edit': true, 'cancel': true},
  });

  @override
  Future<OrderView> selection(String token) async => view;

  @override
  Future<OrderView> setItemQty(String token, String itemId, double q) async {
    log.add('qty:${num3(q)}');
    final broken = fail;
    await hold?.future;
    if (broken) throw const FormatException('offline');
    quantity = q;
    return view;
  }

  @override
  Future<OrderView> removeItem(String token, String itemId) async {
    log.add('remove');
    return view;
  }

  @override
  Future<OrderListPage> orders({int page = 1}) async => const OrderListPage(items: [], total: 0, page: 1, pages: 1);

  @override
  Future<OrderView> confirmSelection(
    String token, {
    String? name,
    String? addressId,
    String? address,
    String? landmark,
    String? phone,
    String? phone2,
    String? comment,
    double? lat,
    double? lng,
  }) async {
    log.add('confirm:${num3(quantity)}');
    confirmed = true;
    return view;
  }
}

final _plus = find.descendant(of: find.byType(QuantityStepper), matching: find.byIcon(LucideIcons.plus));

double _shown(WidgetTester t) => t.widget<QuantityStepper>(find.byType(QuantityStepper)).value;

void main() {
  Future<_Server> open(WidgetTester tester, {bool chat = false}) async {
    useNarrowPhone(tester, height: 2000);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true);
    final server = _Server(ApiClient(env.store));
    final state = ChatState.fromJson({
      'started': true,
      'work': {'isOpen': true},
      'messages': [
        {'id': 'm1', 'direction': 'OUT', 'author': 'BOT', 'text': 'x', 'meta': {'kind': 'selection', 'token': 'tok', 'orderId': 'o1'}, 'createdAt': '2026-12-24T05:00:00Z'},
      ],
    });
    await tester.pumpWidget(
      env.app(
        const SizedBox(),
        router: GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => chat ? const ChatScreen(isRootTab: true) : const SelectionScreen(token: 'tok')),
            GoRoute(path: '/s/:token', builder: (_, _) => Scaffold(body: Text('check-${num3(server.quantity)}'))),
            GoRoute(path: '/orders/:id', builder: (_, _) => const Scaffold(body: Text('order'))),
          ],
        ),
        overrides: [
          listsRepoProvider.overrideWithValue(server),
          chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, state)),
          orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty()),
          chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
        ],
      ),
    );
    await tester.pumpAndSettle();
    return server;
  }

  Future<void> taps(WidgetTester tester, int n) async {
    for (var i = 0; i < n; i++) {
      await tester.tap(_plus);
      await tester.pump(const Duration(milliseconds: 80));
    }
  }

  for (final chat in [false, true]) {
    final where = chat ? 'chat card' : 'order check';

    testWidgets('$where: quick taps change the number and the sum at once, only the last one is sent', (tester) async {
      final server = await open(tester, chat: chat);
      await taps(tester, 5);
      expect(_shown(tester), 7);
      expect(find.text(money(14.5 * 7 + 10, 'ru')), findsWidgets);
      expect(server.log, isEmpty);
      await tester.pump(kQuantitySaveDelay);
      await tester.pumpAndSettle();
      expect(server.log, ['qty:7']);
      expect(_shown(tester), 7);
    });

    testWidgets('$where: an old answer does not change the number on the screen', (tester) async {
      final server = await open(tester, chat: chat);
      server.hold = Completer<void>();
      await taps(tester, 1);
      await tester.pump(kQuantitySaveDelay); // первый запрос в пути
      await taps(tester, 2);
      server.hold!.complete();
      server.hold = null;
      await tester.pump(const Duration(milliseconds: 50));
      expect(_shown(tester), 5);
      await tester.pump(kQuantitySaveDelay);
      await tester.pumpAndSettle();
      expect(server.log, ['qty:3', 'qty:5']);
      expect(_shown(tester), 5);
    });

    testWidgets('$where: confirm right after a tap sends the number from the screen first', (tester) async {
      final server = await open(tester, chat: chat);
      await taps(tester, 2);
      await tester.tap(chat ? find.byKey(const ValueKey('chat-sel-approve')) : find.text('Подтвердить'));
      await tester.pumpAndSettle();
      expect(server.log, ['qty:4', 'confirm:4']);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('$where: not saved — the old number is back, one message, the order is not confirmed', (tester) async {
      final server = await open(tester, chat: chat);
      server
        ..fail = true
        ..hold = Completer<void>();
      await taps(tester, 1);
      await tester.pump(kQuantitySaveDelay);
      await tester.tap(chat ? find.byKey(const ValueKey('chat-sel-approve')) : find.text('Подтвердить'));
      await tester.pump();
      server.hold!.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(_shown(tester), 2);
      expect(server.log, ['qty:3']);
      expect(find.text(errorText(const FormatException('offline'))), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(server.confirmed, isFalse);
      // дальше всё работает
      server.fail = false;
      server.hold = null;
      await taps(tester, 1);
      await tester.pump(kQuantitySaveDelay);
      await tester.pumpAndSettle();
      expect(server.quantity, 3);
    });

    testWidgets('$where: leaving or hiding the app does not lose the last tap', (tester) async {
      final server = await open(tester, chat: chat);
      await taps(tester, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      expect(server.quantity, 3);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await taps(tester, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(server.quantity, 4);
    });
  }

  testWidgets('chat card: one button to the order check, and it opens with the number from the card', (tester) async {
    await open(tester, chat: true);
    expect(find.text('Подробнее'), findsNothing);
    await taps(tester, 1);
    await tester.tap(find.byKey(const ValueKey('chat-sel-edit')));
    await tester.pumpAndSettle();
    expect(find.text('check-3'), findsOneWidget);
  });

  group('Back closes the sheet, not the screen; the input stays (№100)', () {
    final text = find.byKey(const ValueKey('addr-text'));
    String typed(WidgetTester t) => t.widget<EditableText>(find.descendant(of: text, matching: find.byType(EditableText))).controller.text;

    Future<void> back(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    testWidgets('new address in the profile: kept until saved or cancelled (360px, tg)', (tester) async {
      useNarrowPhone(tester, height: 1100);
      final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
      await tester.pumpWidget(env.app(const AddressesScreen()));
      await tester.pumpAndSettle();
      final add = find.widgetWithText(AppButton, 'Илова кардани суроға');
      final cancel = find.byKey(const ValueKey('addr-editor-cancel'));
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(cancel, findsNothing);
      await tester.enterText(text, 'Айнӣ 14');
      await back(tester);
      expect(text, findsNothing);
      expect(find.byType(AddressesScreen), findsOneWidget);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(typed(tester), 'Айнӣ 14');
      await tester.ensureVisible(cancel);
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(typed(tester), isEmpty);
    });

    testWidgets('"Кому и куда" of the list', (tester) async {
      useNarrowPhone(tester, height: 1400);
      final env = await TestEnv.create(profile: CustomerProfile.fromJson({...sampleCustomer, 'addresses': const [], 'onboarded': true}), session: true);
      final server = _Server(ApiClient(env.store));
      await tester.pumpWidget(
        env.homeApp(
          overrides: [
            listsRepoProvider.overrideWithValue(server),
            chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, const ChatState(started: true))),
            orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty()),
            chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final edit = find.byKey(const ValueKey('list-note-delivery'));
      await tester.tap(edit);
      await tester.pumpAndSettle();
      await tester.enterText(text, 'Айни 14');
      await back(tester);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      expect(typed(tester), 'Айни 14');
    });

    testWidgets('contact sheet and "add or new" close with Back', (tester) async {
      useNarrowPhone(tester, height: 900);
      final env = await TestEnv.create();
      AdditionChoice? choice = AdditionChoice.add;
      await tester.pumpWidget(
        env.app(
          Scaffold(
            body: Builder(
              builder: (c) => Column(
                children: [
                  TextButton(onPressed: () => showContactSheet(c), child: const Text('contact')),
                  TextButton(
                    onPressed: () async =>
                        choice = await showAdditionSheet(c, OpenOrder.fromJson({'id': 'o', 'number': 7, 'token': 't', 'mode': 'picking', 'fee': 15})),
                    child: const Text('addition'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text('contact'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 1));
        if (i == 0) {
          await tester.enterText(text, 'Айни 14');
        } else {
          expect(typed(tester), 'Айни 14');
        }
        await back(tester);
        expect(text, findsNothing);
        expect(find.text('contact'), findsOneWidget);
      }
      await tester.tap(find.text('addition'));
      await tester.pumpAndSettle();
      await back(tester);
      expect(choice, isNull);
    });

    testWidgets('another customer does not see it', (tester) async {
      final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true);
      late WidgetRef ref;
      await tester.pumpWidget(
        env.app(
          Consumer(
            builder: (_, r, _) {
              ref = r;
              r.watch(sessionProvider);
              return const SizedBox();
            },
          ),
        ),
      );
      FormDraft<String>(ref, 'x').keep('мой адрес');
      expect(FormDraft<String>(ref, 'x').value, 'мой адрес');
      env.store.clear();
      await tester.pump();
      expect(ref.read(sessionProvider), isNull);
      expect(FormDraft<String>(ref, 'x').value, isNull);
      final contact = ContactDraft()
        ..openFor(null)
        ..phone = '+992 90'
        ..openFor('c1');
      expect(contact.phone, '+992 90'); // гость стал клиентом
      expect((contact..openFor(null)).phone, isNull);
    });
  });

  testWidgets('Stepper: holding grows, scrolling from the button, disabling or releasing stops it', (tester) async {
    var value = 1.0;
    var disabled = false;
    late StateSetter set;
    final env = await TestEnv.create();
    await tester.pumpWidget(
      env.app(
        Scaffold(
          body: StatefulBuilder(
            builder: (_, s) {
              set = s;
              return Center(child: QuantityStepper(value: value, disabled: disabled, onChanged: (v) => s(() => value = v)));
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final at = tester.getCenter(_plus);
    Future<void> wait(int ms) async {
      for (var i = 0; i < ms ~/ 50; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await tester.tapAt(at);
    await wait(1500);
    expect(value, 2); // одно нажатие — ровно один

    var finger = await tester.startGesture(at);
    await wait(900);
    expect(value, greaterThan(4));
    await finger.up();
    var was = value;
    await wait(600);
    expect(value, was);

    finger = await tester.startGesture(at, kind: PointerDeviceKind.touch);
    await wait(100);
    await finger.moveBy(const Offset(0, 60)); // это прокрутка
    was = value;
    await wait(1500);
    expect(value, was);
    await finger.up();

    finger = await tester.startGesture(at);
    await wait(700);
    set(() => disabled = true);
    await tester.pump();
    was = value;
    await wait(600);
    expect(value, was);
    await finger.up();
  });
}
