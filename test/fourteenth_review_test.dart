import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/home/list_note.dart';
import 'package:yordamchi/features/orders/orders_providers.dart';
import 'package:yordamchi/features/selection/product_chooser.dart';
import 'package:yordamchi/features/selection/selection_screen.dart';

import 'account_test_utils.dart';

/// 14-я проверка (28.12.2026): отказ — не список; товара нет в каталоге — просим оператора найти.
class _Lists extends ListsRepo {
  _Lists(super.api, {this.message = false, this.open});

  bool message;
  OpenOrder? open;
  int lists = 0;
  final List<String> asked = [];
  Object? askError;

  @override
  Future<({int count, bool message})> countItems(String text) async => (count: message ? 0 : 1, message: message);

  @override
  Future<OpenOrder?> openOrder() async => open;

  @override
  Future<OrderView> selection(String token) async => OrderView.fromJson(_order(asked.isEmpty ? 'AWAITING_CLIENT' : 'PICKING'));

  @override
  Future<OrderView> askOperator(String token, String text) async {
    if (askError != null) throw askError!;
    asked.add(text);
    return OrderView.fromJson(_order('PICKING'));
  }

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
    lists++;
    return OrderView.fromJson(_order('LIST_RECEIVED'));
  }
}

class _Chat extends FakeChatRepo {
  _Chat(super.store, super.state);

  final List<String?> sent = [];

  @override
  Future<ChatSendResult> send({String? text, bool asList = false, List<String> photos = const [], String? voicePath, int? voiceDuration}) async {
    sent.add(text);
    return const ChatSendResult(kind: 'message', messages: []);
  }
}

class _Catalog extends CatalogRepo {
  _Catalog(super.api);

  @override
  Future<List<ProductLite>> suggest(String q) async => const [];
}

Map<String, dynamic> _order(String status) => {
  'id': 'o1', 'number': 7, 'token': 't1', 'channel': 'IOS', 'source': 'LIST', 'lang': 'ru', 'status': status,
  'items': [
    {'id': 'i1', 'name': 'Хлеб', 'quantity': 1, 'unit': 'PCS', 'price': 50, 'total': 50, 'status': 'FOUND'},
  ],
  'itemsTotal': 50, 'deliveryFee': 10, 'total': 60, 'isOwner': true, 'phone': '992901234567', 'address': 'Рудаки 10',
  'can': {'edit': true, 'confirm': true},
};

void main() {
  final verified = CustomerProfile.fromJson(sampleCustomer);

  testWidgets('list: a refusal goes to the operator as a message, no order and no question about the open one', (tester) async {
    useNarrowPhone(tester);
    final env = await TestEnv.create(profile: verified, session: true);
    final lists = _Lists(ApiClient(env.store), message: true, open: OpenOrder.fromJson({'id': 'o1', 'number': 7, 'mode': 'picking'}));
    final chat = _Chat(env.store, const ChatState(started: true));
    await tester.pumpWidget(
      env.homeApp(
        overrides: [
          listsRepoProvider.overrideWithValue(lists),
          chatRepoProvider.overrideWithValue(chat),
          chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const ValueKey('list-note-text'));
    await tester.enterText(field, 'молоко 2 не надо');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('list-note-submit')));
    await tester.pumpAndSettle();
    expect(chat.sent, ['молоко 2 не надо']);
    expect(lists.lists, 0);
    expect(find.text('chat-tab'), findsOneWidget);
    expect(env.prefs.getString(kListDraftKey) ?? '', '');

    // а со списком всё по-прежнему: спрашиваем про открытый заказ
    lists.message = false;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      env.homeApp(overrides: [listsRepoProvider.overrideWithValue(lists), chatRepoProvider.overrideWithValue(chat)]),
    );
    await tester.pumpAndSettle();
    await tester.enterText(field, 'хлеб 1, молоко не надо');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('list-note-submit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('№7'), findsWidgets);
    expect(chat.sent, hasLength(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('check the order: nothing in the catalog — ask the operator to find it (tg, 360px)', (tester) async {
    useNarrowPhone(tester, height: 1600);
    final env = await TestEnv.create(profile: verified, session: true, lang: 'tg');
    final lists = _Lists(ApiClient(env.store))..askError = const ApiException(400, 'Хато');
    await tester.pumpWidget(
      env.app(
        const SelectionScreen(token: 't1'),
        overrides: [
          listsRepoProvider.overrideWithValue(lists),
          catalogRepoProvider.overrideWithValue(_Catalog(ApiClient(env.store))),
          chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, const ChatState(started: true))),
          myOrdersProvider.overrideWith((ref) async => const []),
          orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty()),
          chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Илова кардани мол'));
    await tester.pumpAndSettle();
    final ask = find.byKey(const ValueKey('ask-operator'));
    expect(ask, findsNothing);
    await tester.enterText(find.descendant(of: find.byType(ProductChooser), matching: find.byType(TextField)), ' чойи   сабзи хушбӯй ');
    await tester.pump();
    expect(ask, findsNothing); // ещё ищем
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.text('Аз оператор хоҳиш кардан, ки «чойи сабзи хушбӯй»-ро ёбад'), findsOneWidget);

    await tester.tap(ask);
    await tester.pumpAndSettle();
    expect(find.text('Хато'), findsOneWidget); // шторка осталась, видно почему
    lists.askError = null;
    await tester.tap(ask);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(lists.asked, ['чойи сабзи хушбӯй']);
    expect(find.byType(ProductChooser), findsNothing);
    expect(find.textContaining('боз ба шумо мефиристем'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
