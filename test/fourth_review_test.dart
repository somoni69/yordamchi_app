import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/app.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/api/session.dart';
import 'package:yordamchi/core/i18n/i18n.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/core/storage.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/cart/cart_controller.dart';
import 'package:yordamchi/features/cart/cart_screen.dart';
import 'package:yordamchi/features/chat/chat_controller.dart';
import 'package:yordamchi/features/chat/chat_widgets.dart';
import 'package:yordamchi/features/home/contact_sheet.dart';
import 'package:yordamchi/features/home/list_draft.dart';
import 'package:yordamchi/features/orders/order_screen.dart';
import 'package:yordamchi/features/orders/order_widgets.dart';
import 'package:yordamchi/features/requests/request_screen.dart';
import 'package:yordamchi/features/selection/selection_screen.dart';

import 'account_test_utils.dart';

/// Четвёртая проверка сайта (ТЗ 23.12.2026) — те же решения в приложении.
class _Repo extends ListsRepo {
  _Repo(super.api, {this.view, this.list = const []});

  final OrderView? view;
  final List<OrderListItem> list;
  final List<Map<String, String?>> sent = [];

  @override
  Future<OpenOrder?> openOrder() async =>
      list.isEmpty ? null : OpenOrder.fromJson({'id': list.first.id, 'number': list.first.number, 'token': 'tok', 'mode': 'picking', 'fee': 15});

  @override
  Future<OrderView> order(String id) async => view!;

  @override
  Future<OrderListPage> orders({int page = 1}) async => OrderListPage(items: list, total: list.length, page: 1, pages: 1);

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
    sent.add({'text': text, 'addTo': addToOrderId, 'repeatOf': repeatOfId, 'addressId': addressId});
    return _order('PICKING');
  }
}

class _ChatRepo extends FakeChatRepo {
  _ChatRepo(super.store, super.state);

  final List<String> answers = [];

  @override
  Future<List<ChatMessage>> answerAddition(String messageId, String action) async {
    answers.add('$messageId:$action');
    return [_addition(state: 'added', extra: {'resultOrderId': 'o9', 'resultOrderNumber': 9})];
  }
}

class _RequestsRepo extends RequestsRepo {
  _RequestsRepo(super.api, this.view);

  final ServiceRequest view;

  @override
  Future<ServiceRequest> get(String id) async => view;
}

class _Realtime extends RealtimeService {
  _Realtime(super.api);

  final messages = StreamController<ChatMessage>.broadcast();

  @override
  Stream<ChatMessage> get chatMessage => messages.stream;

  @override
  void connect() {}
}

class _Cart extends CartController {
  _Cart(this._initial);

  final List<CartLine> _initial;

  @override
  List<CartLine> build() => _initial;

  @override
  Future<int> refreshPrices() async => 0;
}

OrderView _order(String status, {Map<String, dynamic> extra = const {}}) => OrderView.fromJson({
  'id': 'o1',
  'number': 77,
  'token': 'tok',
  'status': status,
  'channel': 'ANDROID',
  'source': 'LIST',
  'lang': 'tg',
  'itemsTotal': 50,
  'deliveryFee': 10,
  'total': 60,
  ...extra,
});

OrderListItem _row(String id, int number, String status) =>
    OrderListItem.fromJson({'id': id, 'number': number, 'status': status, 'channel': 'IOS', 'total': 0, 'itemsCount': 1, 'title': 'Шир', 'canRepeat': false});

ChatMessage _addition({String state = 'pending', Map<String, dynamic> extra = const {}}) => ChatMessage.fromJson({
  'id': 'm1',
  'conversationId': 'cv1',
  'direction': 'IN',
  'author': 'CUSTOMER',
  'text': 'ва боз тухм 10',
  'meta': {'kind': 'addition', 'state': state, 'orderId': 'o9', 'orderNumber': 9, ...extra},
  'createdAt': '2026-12-23T08:00:00Z',
});

ChatMessage _bot(String id, Map<String, dynamic> meta) =>
    ChatMessage.fromJson({'id': id, 'conversationId': 'cv1', 'direction': 'OUT', 'author': 'BOT', 'text': 'текст $id', 'meta': meta});

Map<String, dynamic> _request(String status, {Map<String, dynamic> extra = const {}}) => {
  'id': 'r1',
  'number': 50,
  'form': 'SERVICE',
  'status': status,
  'statusLabel': '',
  'section': {'id': 's', 'slug': 'uslugi', 'name': 'Хизматҳо', 'icon': 'wrench'},
  'category': {'id': 'c', 'name': 'Сантехник'},
  'description': 'Кран мечакад',
  'contactName': 'Фарход',
  'phone': '+992 90 123 45 67',
  'priceNote': 'аз 100 сомонӣ',
  'history': [
    {'status': 'NEW', 'label': '', 'at': '2026-12-20T06:00:00Z'},
  ],
  'createdAt': '2026-12-20T06:00:00Z',
  ...extra,
};

final _noOrderEvents = orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty());
final _noChatEvents = chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty());

void main() {
  testWidgets('List draft: repeat is appended to the started list, survives restart, link is dropped with the text', (tester) async {
    final env = await TestEnv.create();
    ProviderContainer open() {
      final c = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(env.prefs)]);
      addTearDown(c.dispose);
      return c;
    }

    final first = open();
    first.read(listDraftProvider.notifier).setText('соль');
    first.read(listDraftProvider.notifier).addRepeat(const RepeatOf(id: 'o1', number: 5), 'Молоко — 2 шт\nСоль');
    final draft = open().read(listDraftProvider);
    expect(draft.text, 'соль\nМолоко — 2 шт');
    expect(draft.repeatOf?.number, 5);

    first.read(listDraftProvider.notifier).setText(' ');
    expect(first.read(listDraftProvider).repeatOf, isNull);
    expect(open().read(listDraftProvider).repeatOf, isNull);
  });

  testWidgets('Home: while an order is being picked the list asks "add or new" at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 900);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson({...sampleCustomer, 'onboarded': true}), session: true, lang: 'tg');
    final repo = _Repo(ApiClient(env.store), list: [_row('o2', 1168, 'PICKING')]);
    await tester.pumpWidget(
      env.homeApp(
        overrides: [
          listsRepoProvider.overrideWithValue(repo),
          chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, const ChatState(started: true))),
          _noOrderEvents,
          _noChatEvents,
        ],
      ),
    );
    await tester.pumpAndSettle();
    Future<void> submit() async {
      await tester.enterText(find.byKey(const ValueKey('list-note-text')), 'тухм 10');
      await tester.ensureVisible(find.byKey(const ValueKey('list-note-submit')));
      await tester.tap(find.byKey(const ValueKey('list-note-submit')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await submit();
    expect(find.text('Илова ба фармоиши №1168'), findsOneWidget);
    // Закрыли — ничего не отправлено, список на месте.
    Navigator.of(tester.element(find.byKey(const ValueKey('addition-add')))).pop();
    await tester.pumpAndSettle();
    expect(repo.sent, isEmpty);
    expect(find.text('тухм 10'), findsOneWidget);

    await submit();
    await tester.tap(find.byKey(const ValueKey('addition-add')));
    await tester.pumpAndSettle();
    expect(repo.sent.single, {'text': 'тухм 10', 'addTo': 'o2', 'repeatOf': null, 'addressId': null});
    expect(find.text('chat-tab'), findsOneWidget);
    expect(env.prefs.getString(kListDraftKey), isNull);
  });

  testWidgets('Home: "new order" goes the usual way, a question is not asked about', (tester) async {
    useNarrowPhone(tester, height: 900);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson({...sampleCustomer, 'onboarded': true}), session: true);
    final repo = _Repo(ApiClient(env.store), list: [_row('o2', 1168, 'PICKING')]);
    await tester.pumpWidget(env.homeApp(overrides: [listsRepoProvider.overrideWithValue(repo), _noOrderEvents, _noChatEvents]));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('list-note-text')), 'яйца 10');
    await tester.ensureVisible(find.byKey(const ValueKey('list-note-submit')));
    await tester.tap(find.byKey(const ValueKey('list-note-submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('addition-new')));
    await tester.pumpAndSettle();
    expect(repo.sent.single, {'text': 'яйца 10', 'addTo': null, 'repeatOf': null, 'addressId': 'a1'});
  });

  testWidgets('Chat: "add or new" under the message, then a link to the order', (tester) async {
    useNarrowPhone(tester, height: 900);
    final env = await TestEnv.create(session: true, lang: 'tg');
    final repo = _ChatRepo(env.store, ChatState(started: true, messages: [_addition()]));
    String? opened;
    await tester.pumpWidget(
      env.app(
        Scaffold(
          body: Consumer(
            builder: (_, ref, _) => ListView(
              children: [
                for (final m in ref.watch(chatControllerProvider).value?.messages ?? const <ChatMessage>[])
                  ChatBubble(message: m, onOpenOrder: (id) => opened = id),
              ],
            ),
          ),
        ),
        overrides: [chatRepoProvider.overrideWithValue(repo), _noOrderEvents, _noChatEvents],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Фармоиши нав'), findsOneWidget);
    await tester.tap(find.text('Илова ба фармоиши №9'));
    await tester.pumpAndSettle();
    expect(repo.answers, ['m1:add']);
    expect(find.byKey(const ValueKey('chat-addition')), findsNothing);
    await tester.tap(find.text('Ба фармоиши №9 илова кардем'));
    expect(opened, 'o9');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Chat: a picked order can no longer be extended', (tester) async {
    final env = await TestEnv.create();
    await tester.pumpWidget(env.app(Scaffold(body: ChatBubble(message: _addition(extra: {'canAdd': false})))));
    await tester.pumpAndSettle();
    expect(find.text('Заказ №9 уже доставлен'), findsOneWidget);
    expect(find.text('Добавить к заказу №9'), findsNothing);
    expect(find.text('Новый заказ'), findsOneWidget);
  });

  testWidgets('Order cancelled by the client keeps its lines and names the status once at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 1600);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    Future<void> open(OrderView o) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        env.app(const OrderScreen(id: 'o1'), overrides: [listsRepoProvider.overrideWithValue(_Repo(ApiClient(env.store), view: o)), _noOrderEvents]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
    }

    final lines = {
      'cancelReason': 'Отменён клиентом',
      'picking': true,
      'listComment': 'занг назанед',
      'notFound': [
        {'id': 'i1', 'position': 0, 'sourceLine': 'пиёз халта', 'name': 'Пиёз', 'qtyUnclear': true, 'status': 'REVIEW'},
        {'id': 'i2', 'position': 1, 'sourceLine': 'хокаи шустушӯй', 'status': 'NOT_FOUND'},
      ],
    };
    await open(_order('CANCELLED', extra: {...lines, 'cancelledByClient': true}));
    expect(find.text('Шумо фармоишро бекор кардед'), findsOneWidget);
    expect(find.textContaining('Отменён клиентом'), findsNothing);
    expect(find.text('Пиёз'), findsOneWidget);
    expect(find.text('Оператор миқдорро аниқ мекунад'), findsOneWidget);
    expect(find.text('Оператор меёбад'), findsOneWidget);
    expect(find.text('Хоҳиши шумо'), findsOneWidget);
    expect(find.text('Ин молҳо ҳоло ба ҳисоб дохил нестанд.'), findsNothing);

    await open(_order('CANCELLED', extra: {...lines, 'picking': false}));
    expect(find.text('Фармоиш бекор шуд'), findsOneWidget);
    expect(find.text('Сабаб: Отменён клиентом'), findsOneWidget);
    expect(find.byKey(const ValueKey('order-pending-lines')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Totals name the sum "without truck delivery" until the truck is priced (320px, tg)', (tester) async {
    tester.view.physicalSize = const Size(640, 1200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final env = await TestEnv.create(lang: 'tg');
    Widget block(double? fee) => env.app(
      Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: TotalsBlock(itemsTotal: 1234.5, deliveryFee: 0, needsTruck: true, truckFee: fee, total: 1234.5, totalSize: 24),
        ),
      ),
    );
    await tester.pumpWidget(block(null));
    await tester.pumpAndSettle();
    expect(find.text('Ҳамагӣ бе расонидан бо мошини боркаш'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(block(200));
    await tester.pumpAndSettle();
    expect(find.text('Ҳамагӣ'), findsOneWidget);
  });

  testWidgets('Request page: four steps, answer time, chat when late, no history at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 1500);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    Future<void> open(Map<String, dynamic> json) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        env.app(
          const RequestScreen(id: 'r1'),
          overrides: [
            requestsRepoProvider.overrideWithValue(_RequestsRepo(ApiClient(env.store), ServiceRequest.fromJson(json))),
            requestChangedStreamProvider.overrideWith((ref) => const Stream<RequestChangedEvent>.empty()),
            _noChatEvents,
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await open(_request('NEW', extra: {'answerText': 'Оператор дер мекунад', 'answerLate': true}));
    expect(find.textContaining('Дархостро гирифтем · 20 декабр'), findsOneWidget);
    expect(find.text('Оператор дер мекунад'), findsOneWidget);
    expect(find.byKey(const ValueKey('order-write-chat')), findsOneWidget);
    expect(find.byKey(const ValueKey('req-call-store')), findsOneWidget); // телефон есть в настройках
    expect(find.textContaining('аз 100 сомонӣ', findRichText: true), findsOneWidget);

    await open(_request('IN_PROGRESS', extra: {
      'master': {'name': 'Баҳром', 'phone': '+992 91 555 44 33', 'tel': '+992915554433'},
    }));
    expect(find.textContaining('Усто таъин шуд'), findsOneWidget);
    expect(find.textContaining('аз 100 сомонӣ', findRichText: true), findsOneWidget);

    await open(_request('CANCELLED', extra: {'cancelledByClient': true, 'cancelReason': 'x'}));
    expect(find.text('Шумо дархостро бекор кардед'), findsOneWidget);
    expect(find.text('Сабаб: x'), findsNothing);
  });

  testWidgets('Contact sheet: phone first with the cursor, input is kept after closing', (tester) async {
    useNarrowPhone(tester, height: 700);
    final env = await TestEnv.create();
    await tester.pumpWidget(
      env.app(
        Scaffold(
          body: Builder(builder: (context) => TextButton(onPressed: () => showContactSheet(context), child: const Text('open'))),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    bool focused(String key) =>
        tester.state<EditableTextState>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText))).widget.focusNode.hasFocus;
    double top(String key) => tester.getTopLeft(find.byKey(ValueKey(key))).dy;
    expect(focused('contact-phone'), isTrue);
    expect(top('contact-phone') < top('contact-name') && top('contact-name') < top('addr-text'), isTrue);
    expect(top('addr-text') < top('addr-geo-btn') && top('addr-geo-btn') < top('addr-landmark'), isTrue);

    await tester.enterText(find.byKey(const ValueKey('contact-phone')), '901234567');
    await tester.enterText(find.byKey(const ValueKey('addr-text')), 'Рудаки 10');
    await tester.tap(find.byKey(const ValueKey('contact-submit')));
    await tester.pumpAndSettle();
    expect(focused('contact-name'), isTrue); // первая ошибка по порядку полей
    expect(find.text('Напишите имя — хотя бы 2 буквы').hitTestable(), findsOneWidget);

    Navigator.of(tester.element(find.byKey(const ValueKey('contact-phone')))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('+992 90 123 45 67'), findsOneWidget);
    expect(find.text('Рудаки 10'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cart: at the minimum the stepper removes the line, and it can be returned', (tester) async {
    useNarrowPhone(tester, height: 1600);
    final env = await TestEnv.create();
    final bread = Product.fromJson({'id': 'p1', 'slug': 'p1', 'name': 'Хлеб', 'price': 5, 'unit': 'PCS', 'inStock': true, 'isActive': true});
    await tester.pumpWidget(
      env.app(
        const CartScreen(),
        overrides: [
          sectionsProvider.overrideWith((ref) async => const []),
          cartProvider.overrideWith(() => _Cart([CartLine(product: bread, quantity: 1)])),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(CartScreen)));
    expect(find.byTooltip('Удалить из корзины'), findsNothing);
    expect(find.textContaining(RegExp('Комментарий.* · необязательно'), findRichText: true), findsOneWidget);
    await tester.tap(find.byIcon(LucideIcons.trash2).first);
    await tester.pumpAndSettle();
    expect(container.read(cartProvider), isEmpty);
    await tester.tap(find.text('Вернуть'));
    await tester.pumpAndSettle();
    expect(container.read(cartProvider).single.quantity, 1);
  });

  test('order address that is not among the saved ones is not replaced by the default', () {
    const saved = [Address(id: 'a1', text: 'Рудаки 10', isDefault: true)];
    expect(defaultSelectionAddressId(saved, 'Сомони 5'), isNull);
    expect(defaultSelectionAddressId(saved, 'Рудаки 10'), 'a1');
    expect(defaultSelectionAddressId(saved, null), 'a1');
    expect(usableOrderAddress(_order('AWAITING_CLIENT', extra: {'address': 'Tajikistan'})), isNull);
    expect(usableOrderAddress(_order('AWAITING_CLIENT', extra: {'address': 'Tajikistan', 'lat': 38.5, 'lng': 68.7})), 'Tajikistan');
  });

  testWidgets('App: "list accepted" is one line without the chat badge, own confirmation is silent', (tester) async {
    final env = await TestEnv.create();
    late _Realtime realtime;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(env.prefs),
          sessionStoreProvider.overrideWithValue(SessionStore(env.prefs)),
          dictionariesProvider.overrideWithValue(env.dicts),
          realtimeProvider.overrideWith((ref) => realtime = _Realtime(ref.watch(apiClientProvider))),
        ],
        child: const YordamchiApp(),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    int unread() => container.read(chatUnreadCountProvider);

    realtime.messages.add(_bot('b1', {'kind': 'autoreply', 'event': 'accepted', 'orderId': 'o1', 'number': 12}));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Список №12 принят'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Список №12 принят'), findsOneWidget);
    expect(tester.getSize(find.byType(SnackBar)).height, lessThanOrEqualTo(76)); // 64 + отступ снизу
    expect(unread(), 0);

    container.read(confirmedHereProvider).add('o1');
    realtime.messages.add(_bot('b2', {'kind': 'status', 'status': 'CONFIRMED', 'event': 'confirmed', 'orderId': 'o1', 'number': 12}));
    await tester.pump(const Duration(milliseconds: 100));
    expect(unread(), 0);
    realtime.messages.add(_bot('b3', {'kind': 'status', 'status': 'WITH_COURIER', 'orderId': 'o1'}));
    await tester.pump(const Duration(milliseconds: 100));
    expect(unread(), 1);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    await realtime.messages.close();
  });
}
