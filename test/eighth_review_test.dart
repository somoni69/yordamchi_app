import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/audio/voice_service.dart';
import 'package:yordamchi/core/format/format.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/catalog/product_screen.dart';
import 'package:yordamchi/features/chat/chat_screen.dart';
import 'package:yordamchi/features/chat/voice_tile.dart';
import 'package:yordamchi/features/orders/order_screen.dart';
import 'package:yordamchi/features/orders/orders_screen.dart';
import 'package:yordamchi/shared/widgets/widgets.dart';

import 'account_test_utils.dart';

/// 8-я проверка сайта (24.12.2026) — те же решения в приложении.
class _Recorder extends VoiceRecorderService {
  @override
  Future<VoiceStartStatus> start() async => VoiceStartStatus.started;

  @override
  Future<String?> stop() async => 'no-such-dir/list.m4a';

  @override
  Future<void> cancel() async {}

  @override
  void dispose() {}
}

class _Repo extends ListsRepo {
  _Repo(super.api, {this.open, this.view});

  final OpenOrder? open;
  final OrderView? view;
  final List<String> sent = [];
  bool fail = false;

  @override
  Future<OpenOrder?> openOrder() async => open;

  @override
  Future<OrderView> order(String id) async => view!;

  @override
  Future<OrderView> selection(String token) async => view!;

  @override
  Future<OrderListPage> orders({int page = 1}) async => const OrderListPage(items: [], total: 0, page: 1, pages: 1);

  @override
  Future<OrderView> sendList({
    String? text,
    String? comment,
    List<String> photos = const [],
    String? name,
    String? phone,
    String? addressId,
    String? address,
    String? landmark,
    double? lat,
    double? lng,
    String? addToOrderId,
    String? repeatOfId,
    bool newOrder = false,
    String? voicePath,
    int? voiceDuration,
  }) async {
    sent.add('$text|$voicePath|$voiceDuration|$addToOrderId');
    if (fail) throw DioException(requestOptions: RequestOptions());
    return _order('PICKING');
  }
}

class _ChatRepo extends FakeChatRepo {
  _ChatRepo(super.store, super.state);

  int sends = 0;

  @override
  Future<ChatSendResult> send({String? text, bool asList = false, List<String> photos = const [], String? voicePath, int? voiceDuration}) async {
    sends++;
    return const ChatSendResult(kind: 'message');
  }
}

OrderView _order(String status, {Map<String, dynamic> extra = const {}}) => OrderView.fromJson({
  'id': 'o1', 'number': 77, 'token': 'tok', 'status': status, 'channel': 'ANDROID', 'source': 'LIST', 'lang': 'ru',
  'items': const [], 'itemsTotal': 0, 'deliveryFee': 15, 'total': 0, 'isOwner': true, ...extra,
});

Product _product(String name, {Map<String, dynamic> extra = const {}}) =>
    Product.fromJson({'id': 'p1', 'slug': 'p1', 'name': name, 'price': 120, 'unit': 'PCS', 'inStock': true, 'isActive': true, ...extra});

final _noOrderEvents = orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty());
final _noChatEvents = chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty());

void main() {
  test('splitSize: the volume or weight at the end of the name', () {
    expect(splitSize('Краска водоэмульсионная белая, 10 л'), (title: 'Краска водоэмульсионная белая', size: '10\u00A0л'));
    expect(splitSize('Молоко 2,5%, 1 л').size, '1\u00A0л');
    expect(splitSize('Вода 6×1,5 л').size, '6×1,5\u00A0л');
    expect(splitSize('Яйца, 10 шт.').size, '10\u00A0шт');
    expect(splitSize('Хлеб'), (title: 'Хлеб', size: ''));
    expect(splitSize('Кабель 3 м').size, '');
    expect(keepUnits('Йогурт 400 г вишня'), 'Йогурт 400\u00A0г вишня');
    expect(keepUnits('5 листов'), '5 листов');
  });

  group('Voice list', () {
    Future<(_Repo, _ChatRepo)> open(WidgetTester tester, {OpenOrder? openOrder}) async {
      useNarrowPhone(tester, height: 1400);
      final env = await TestEnv.create(profile: CustomerProfile.fromJson({...sampleCustomer, 'onboarded': true}), session: true);
      final repo = _Repo(ApiClient(env.store), open: openOrder);
      final chat = _ChatRepo(env.store, const ChatState(started: true));
      await tester.pumpWidget(
        env.homeApp(
          overrides: [
            listsRepoProvider.overrideWithValue(repo),
            chatRepoProvider.overrideWithValue(chat),
            voiceRecorderProvider.overrideWithValue(_Recorder()),
            _noOrderEvents,
            _noChatEvents,
          ],
        ),
      );
      await tester.pumpAndSettle();
      return (repo, chat);
    }

    Future<void> record(WidgetTester tester) async {
      await tester.ensureVisible(find.byKey(const ValueKey('list-note-voice')));
      await tester.tap(find.byKey(const ValueKey('list-note-voice')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> tap(WidgetTester tester, Finder f) async {
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    final submit = find.byKey(const ValueKey('list-note-submit'));

    testWidgets('is an order at once, with the text in one request, and not a chat message', (tester) async {
      final (repo, chat) = await open(tester);
      // с голосовым даже вопрос — часть списка
      await tester.enterText(find.byKey(const ValueKey('list-note-text')), 'есть хлеб?');
      await record(tester);
      await tap(tester, submit);
      expect(repo.sent, ['есть хлеб?|no-such-dir/list.m4a|2|null']);
      expect(chat.sends, 0);
      expect(find.text('chat-tab'), findsOneWidget);
    });

    testWidgets('"Done" keeps the record: listen, delete or send', (tester) async {
      final (repo, _) = await open(tester);
      await record(tester);
      await tap(tester, find.text('Готово'));
      expect(repo.sent, isEmpty);
      expect(find.byKey(const ValueKey('list-note-recorded')), findsOneWidget);
      expect(find.text('0:02'), findsOneWidget);
      await tap(tester, find.byTooltip('Удалить запись'));
      expect(find.byKey(const ValueKey('list-note-recorded')), findsNothing);
      await tap(tester, submit);
      expect(repo.sent, isEmpty);
    });

    testWidgets('asks about the open order; closing the question or a lost network keeps the record', (tester) async {
      final (repo, _) = await open(tester, openOrder: OpenOrder.fromJson({'id': 'o7', 'number': 7, 'token': 't', 'mode': 'picking', 'fee': 15}));
      await record(tester);
      await tap(tester, submit);
      Navigator.of(tester.element(find.byKey(const ValueKey('addition-add')))).pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('list-note-recorded')), findsOneWidget);
      repo.fail = true;
      await tap(tester, submit);
      await tap(tester, find.byKey(const ValueKey('addition-add')));
      expect(find.byKey(const ValueKey('list-note-recorded')), findsOneWidget);
      repo.fail = false;
      await tap(tester, submit);
      await tap(tester, find.byKey(const ValueKey('addition-add')));
      expect(repo.sent, List.filled(2, '|no-such-dir/list.m4a|2|o7'));
      await tester.pump(const Duration(seconds: 10));
    });
  });

  testWidgets('Order: the record is in the order, "listening" only while picking (320px, tg)', (tester) async {
    tester.view.physicalSize = const Size(640, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    for (final (status, listening) in [('PICKING', findsOneWidget), ('ASSEMBLING', findsNothing)]) {
      final view = _order(status, extra: {
        'listVoice': [{'url': '/uploads/voice/a.m4a', 'duration': 14.4}],
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        env.app(const OrderScreen(id: 'o1'), overrides: [listsRepoProvider.overrideWithValue(_Repo(ApiClient(env.store), view: view)), _noOrderEvents]),
      );
      // пока подбирают, на странице крутится индикатор
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(tester.takeException(), isNull);
      expect(find.byType(VoiceTile), findsOneWidget);
      expect(find.text('0:14'), findsOneWidget);
      expect(find.text('Рӯйхати шуморо гӯш мекунем'), listening);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('My orders: a voice order without goods is called "Голосовой список"', (tester) async {
    useNarrowPhone(tester);
    final env = await TestEnv.create();
    OrderListItem item(String title) =>
        OrderListItem.fromJson({'id': 'o', 'number': 5, 'status': 'PICKING', 'total': 0, 'title': title, 'voice': true});
    await tester.pumpWidget(env.app(Scaffold(body: Column(children: [OrderRow(order: item('')), OrderRow(order: item('Хлеб'))]))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Голосовой список'), findsOneWidget);
    expect(find.textContaining('Хлеб'), findsOneWidget);
  });

  testWidgets('Chat: a voice message gets the time of the answer, and no promise once it has passed', (tester) async {
    useNarrowPhone(tester);
    for (final (ago, open, note) in [
      (1, true, 'Оператор послушает и ответит примерно за 15 минут'),
      (20, true, 'Передали оператору, ответит здесь'),
      (1, false, 'Оператор послушает и ответит '),
    ]) {
      final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true);
      final state = ChatState.fromJson({
        'started': true,
        'answerMin': 15,
        'work': {'isOpen': open},
        'messages': [
          {
            'id': 'm1', 'direction': 'IN', 'author': 'CUSTOMER',
            'attachments': [{'url': '/v.m4a', 'kind': 'audio', 'duration': 3}],
            'createdAt': DateTime.now().toUtc().subtract(Duration(minutes: ago)).toIso8601String(),
          },
        ],
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        env.app(
          const ChatScreen(isRootTab: true),
          overrides: [
            chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, state)),
            listsRepoProvider.overrideWithValue(_Repo(ApiClient(env.store))),
            _noOrderEvents,
            _noChatEvents,
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byKey(const ValueKey('chat-handed')), matching: find.textContaining(note)), findsOneWidget, reason: '$ago $open');
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Chat: "Изменить" in the order card opens the order check', (tester) async {
    useNarrowPhone(tester, height: 1100);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true);
    final view = _order('AWAITING_CLIENT', extra: {
      'items': [{'id': 'i1', 'position': 0, 'name': 'Молоко', 'productId': 'p', 'unit': 'PCS', 'price': 14, 'quantity': 2, 'lineTotal': 28, 'status': 'FOUND'}],
      'itemsTotal': 28, 'total': 43, 'can': {'confirm': true, 'cancel': true},
    });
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
            GoRoute(path: '/', builder: (_, _) => const ChatScreen(isRootTab: true)),
            GoRoute(path: '/s/:token', builder: (_, s) => Scaffold(body: Text('check-${s.pathParameters['token']}'))),
          ],
        ),
        overrides: [
          chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, state)),
          listsRepoProvider.overrideWithValue(_Repo(ApiClient(env.store), view: view)),
          _noOrderEvents,
          _noChatEvents,
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('chat-sel-edit')));
    await tester.pumpAndSettle();
    expect(find.text('check-tok'), findsOneWidget);
  });

  testWidgets('Product card: the volume is visible under a long name, cards stay equal (text x1.3)', (tester) async {
    useNarrowPhone(tester);
    final env = await TestEnv.create();
    await tester.pumpWidget(
      env.app(
        MediaQuery(
          data: const MediaQueryData(size: Size(360, 780), textScaler: TextScaler.linear(1.3)),
          child: Scaffold(
            body: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final n in ['Краска водоэмульсионная для потолков и стен супербелая матовая, 10 л', 'Хлеб'])
                  Expanded(child: ProductCard(product: _product(n))),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('10\u00A0л'), findsOneWidget);
    final cards = find.byType(ProductCard);
    expect(tester.getSize(cards.first).height, tester.getSize(cards.last).height);
    expect(tester.getBottomLeft(find.byKey(const ValueKey('product-size'))).dy, lessThan(tester.getTopLeft(find.byIcon(LucideIcons.plus).first).dy));
  });

  testWidgets('Product page: name and price are visible without scrolling at 320×568', (tester) async {
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final env = await TestEnv.create();
    final p = _product('Краска водоэмульсионная белая, 10 л', extra: {'brand': 'Tikkurila'});
    await tester.pumpWidget(env.app(const ProductScreen(slug: 'p1'), overrides: [productProvider('p1').overrideWith((ref) async => p)]));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final list = tester.getRect(find.byType(ListView).first);
    final price = tester.getRect(find.descendant(of: find.byType(ListView).first, matching: find.textContaining('120')).first);
    expect(price.bottom, lessThanOrEqualTo(list.bottom));
  });

  testWidgets('Narrow screens: note buttons are whole at 280px', (tester) async {
    tester.view.physicalSize = const Size(560, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final loader = FontLoader('Inter')..addFont(rootBundle.load('assets/fonts/Inter-SemiBold.ttf'));
    await tester.runAsync(loader.load);
    final env = await TestEnv.create(lang: 'tg');
    await tester.pumpWidget(
      env.homeApp(overrides: [listsRepoProvider.overrideWithValue(_Repo(ApiClient(env.store))), _noOrderEvents, _noChatEvents]),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // друг под другом, одной ширины
    final photo = tester.getRect(find.widgetWithText(AppButton, 'Акси рӯйхат'));
    final voice = tester.getRect(find.widgetWithText(AppButton, 'Бо овоз'));
    expect(voice.top, greaterThan(photo.bottom));
    expect(voice.width, photo.width);
    expect(photo.right, lessThan(280));
  });
}
