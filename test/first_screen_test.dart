import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/location/location_service.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/chat_repo.dart';
import 'package:yordamchi/data/repositories/lists_repo.dart';
import 'package:yordamchi/features/chat/notify_buttons.dart';
import 'package:yordamchi/features/home/list_note.dart';
import 'package:yordamchi/features/orders/order_screen.dart';
import 'package:yordamchi/shared/widgets/address_fields.dart';

import 'account_test_utils.dart';

class _TrackingChatRepo extends FakeChatRepo {
  _TrackingChatRepo(super.store, super.state);

  String? startedName;
  String? startedPhone;
  final List<String> sentMessages = [];

  @override
  Future<ChatState> start({String? name, String? phone, AddressInput? address}) async {
    startedName = name;
    startedPhone = phone;
    return state.copyWith(started: true, needsOnboarding: false, name: name, phone: phone);
  }

  @override
  Future<ChatSendResult> send({
    String? text,
    bool asList = false,
    List<String> photos = const [],
    String? voicePath,
    int? voiceDuration,
  }) async {
    if (text != null) sentMessages.add(text);
    return const ChatSendResult(kind: 'message', messages: []);
  }
}

class _TrackingListsRepo extends ListsRepo {
  _TrackingListsRepo(super.api, {this.orderView});

  OrderView? orderView;
  int sendListCalls = 0;

  @override
  Future<OrderView> order(String id) async => orderView!;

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
    sendListCalls++;
    return orderView!;
  }
}

void main() {
  test('isQuestionLine and appendDraftLine helpers', () {
    expect(isQuestionLine('Есть ли зелёный чай?'), isTrue);
    expect(isQuestionLine('Есть ли чай?  '), isTrue);
    expect(isQuestionLine('молоко 2\nесть ли чай?'), isFalse);
    expect(isQuestionLine('молоко 2\nхлеб'), isFalse);
    expect(isQuestionLine('   '), isFalse);

    expect(appendDraftLine('', 'чай зеленый'), 'чай зеленый');
    expect(appendDraftLine('молоко 2', 'чай зеленый'), 'молоко 2\nчай зеленый');
    expect(appendDraftLine('молоко 2\nЧай зеленый', 'чай зеленый'), 'молоко 2\nЧай зеленый');
  });

  testWidgets('ListNote keeps draft when contact sheet is dismissed and routes question to chat without address', (tester) async {
    useNarrowPhone(tester, height: 900);
    final env = await TestEnv.create(lang: 'ru');
    final chatRepo = _TrackingChatRepo(
      env.store,
      ChatState.fromJson({'started': false, 'needsOnboarding': true, 'messages': [], 'work': {'isOpen': true}}),
    );
    final listsRepo = _TrackingListsRepo(ApiClient(env.store));

    await tester.pumpWidget(
      env.app(
        const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: ListNote(
              sendViaChat: true,
              navigateToChatOnSend: false,
              showCommentButton: false,
              initialAdd: 'Есть ли чай?',
            ),
          ),
        ),
        overrides: [
          chatRepoProvider.overrideWithValue(chatRepo),
          listsRepoProvider.overrideWithValue(listsRepo),
          chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(env.prefs.getString(kListDraftKey), 'Есть ли чай?');

    // Нажимаем «Отправить» — открывается шторка «Кому ответить?» (без адреса).
    await tester.tap(find.byKey(const ValueKey('list-note-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Кому ответить?'), findsOneWidget);
    expect(find.byKey(const ValueKey('addr-text')), findsNothing);

    // Закрываем шторку — черновик остаётся на месте.
    Navigator.of(tester.element(find.byKey(const ValueKey('contact-phone')))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(env.prefs.getString(kListDraftKey), 'Есть ли чай?');
    expect(find.text('Есть ли чай?'), findsOneWidget);

    // Отправляем снова и заполняем только телефон и имя — вопрос уходит в чат, не в POST /lists.
    await tester.tap(find.byKey(const ValueKey('list-note-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400)); // шторка на месте: пока выезжает, нажатия не считаются
    await tester.enterText(find.byKey(const ValueKey('contact-phone')), '901234567');
    await tester.enterText(find.byKey(const ValueKey('contact-name')), 'Али');
    await tester.tap(find.byKey(const ValueKey('contact-submit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(tester.takeException(), isNull);
    expect(listsRepo.sendListCalls, 0);
    expect(chatRepo.startedName, 'Али');
    expect(chatRepo.sentMessages, ['Есть ли чай?']);
    expect(env.prefs.getString(kListDraftKey), isNull);
  });

  testWidgets('OrderScreen during PICKING shows draftNote, itemsSoFar, youWrote and pending operatorPicks block at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 1100);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    final order = OrderView.fromJson({
      'id': 'o_pick',
      'number': 55,
      'token': 'tok_pick',
      'status': 'PICKING',
      'channel': 'ANDROID',
      'source': 'LIST',
      'lang': 'tg',
      'listText': 'нон 2\nчой',
      'listComment': 'Нони тоза биёред',
      'answer': 'Дар 15 дақиқа ҷавоб медиҳем',
      'items': [
        {
          'id': 'i1',
          'position': 1,
          'sourceLine': 'нон 2',
          'name': 'Нон',
          'unit': 'PCS',
          'isWeighted': false,
          'price': 5,
          'quantity': 2,
          'lineTotal': 10,
          'status': 'FOUND',
        },
      ],
      'notFound': [
        {
          'id': 'i2',
          'position': 2,
          'sourceLine': 'чой сабз',
          'unit': 'PCS',
          'isWeighted': false,
          'price': 0,
          'quantity': 1,
          'lineTotal': 0,
          'status': 'REVIEW',
        },
      ],
      'itemsTotal': 10,
      'deliveryFee': 10,
      'total': 20,
      'hasWeighted': false,
      'weightPending': false,
    });
    final listsRepo = _TrackingListsRepo(ApiClient(env.store), orderView: order);

    await tester.pumpWidget(
      env.app(
        const OrderScreen(id: 'o_pick'),
        overrides: [
          listsRepoProvider.overrideWithValue(listsRepo),
          orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty()),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(tester.takeException(), isNull);
    expect(find.text('Пешакӣ. Оператор мавҷудият ва нархҳоро месанҷад ва фармоишро барои тасдиқ ба шумо мефиристад.'), findsOneWidget);
    expect(find.text('Чӣ ёфтем'), findsOneWidget);
    expect(find.text('Дар 15 дақиқа ҷавоб медиҳем'), findsOneWidget);
    expect(find.text('Шумо навиштед: нон 2'), findsOneWidget);
    expect(find.byKey(const ValueKey('order-list-comment')), findsOneWidget);
    expect(find.text('Хоҳиши шумо'), findsOneWidget);
    expect(find.text('Нони тоза биёред'), findsOneWidget);
    expect(find.byKey(const ValueKey('order-pending-lines')), findsOneWidget);
    expect(find.text('чой сабз'), findsOneWidget);
    expect(find.text('Оператор меёбад'), findsOneWidget);
    expect(find.text('Ин молҳо ҳоло ба маблағ дохил нестанд.'), findsOneWidget);
  });

  testWidgets('TelegramNotifyBlock shows link button when unlinked at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 600);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');

    await tester.pumpWidget(
      env.app(
        const Scaffold(body: Padding(padding: EdgeInsets.all(16), child: TelegramNotifyBlock(card: true))),
        overrides: [
          notifyStateProvider.overrideWith(
            (ref) async => const NotifyState(telegram: TelegramNotify(url: 'https://t.me/yordamchi_bot?start=n_abc', linked: false)),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('notify-telegram')), findsOneWidget);
    expect(find.text('Вақте ки тайёр шуд, ба куҷо хабар диҳем?'), findsOneWidget);
    expect(find.text('Огоҳӣ дар Telegram'), findsOneWidget);
  });

  testWidgets('TelegramNotifyBlock shows status when linked at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 600);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');

    await tester.pumpWidget(
      env.app(
        const Scaffold(body: Padding(padding: EdgeInsets.all(16), child: TelegramNotifyBlock(card: true))),
        overrides: [
          notifyStateProvider.overrideWith(
            (ref) async => const NotifyState(telegram: TelegramNotify(url: 'https://t.me/yordamchi_bot?start=n_abc', linked: true)),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('notify-telegram-on')), findsOneWidget);
    expect(find.text('Ба Telegram-и шумо менависем'), findsOneWidget);
  });

  test('isVagueAddress rejects city/country only and accepts streets/districts', () {
    expect(isVagueAddress('Душанбе'), isTrue);
    expect(isVagueAddress('г. Душанбе'), isTrue);
    expect(isVagueAddress('Tajikistan, Dushanbe'), isTrue);
    expect(isVagueAddress('Тоҷикистон'), isTrue);
    expect(isVagueAddress('марказ'), isTrue);
    expect(isVagueAddress(''), isTrue);

    expect(isVagueAddress('ул. Рудаки 10'), isFalse);
    expect(isVagueAddress('мкр. 61, дом 5'), isFalse);
    expect(isVagueAddress('напротив школы №5'), isFalse);
    expect(isVagueAddress('кӯч. Сомонӣ 25'), isFalse);
  });

  test('Product.isTruckDelivery prefers needsTruck over section.truckDelivery', () {
    final lightInTruckSection = Product.fromJson({
      'id': 'p1',
      'sku': 'S1',
      'slug': 's1',
      'name': 'Краска 1 л',
      'price': 50,
      'unit': 'PCS',
      'needsTruck': false,
      'section': {'id': 'sec1', 'slug': 'stroy', 'name': 'Стройматериалы', 'truckDelivery': true},
    });
    expect(lightInTruckSection.isTruckDelivery, isFalse);

    final heavyProduct = Product.fromJson({
      'id': 'p2',
      'sku': 'S2',
      'slug': 's2',
      'name': 'Цемент М400',
      'price': 65,
      'unit': 'BAG',
      'needsTruck': true,
      'section': {'id': 'sec2', 'slug': 'home', 'name': 'Дом', 'truckDelivery': false},
    });
    expect(heavyProduct.isTruckDelivery, isTrue);

    final legacyProduct = Product.fromJson({
      'id': 'p3',
      'sku': 'S3',
      'slug': 's3',
      'name': 'Песок',
      'price': 200,
      'unit': 'TON',
      'section': {'id': 'sec1', 'slug': 'stroy', 'name': 'Стройматериалы', 'truckDelivery': true},
    });
    expect(legacyProduct.isTruckDelivery, isTrue);
  });

  testWidgets('AddressDraft.validate rejects vague address unless landmark or point is given', (tester) async {
    final env = await TestEnv.create(lang: 'ru');
    String? errVague;
    String? errWithLandmark;
    String? errWithPoint;
    await tester.pumpWidget(
      env.app(
        Builder(
          builder: (context) {
            errVague = const AddressDraft(text: 'г. Душанбе').validate(context);
            errWithLandmark = const AddressDraft(text: 'г. Душанбе', landmark: 'напротив школы №5').validate(context);
            errWithPoint = const AddressDraft(text: 'Душанбе', point: GeoPoint(lat: 38.56, lng: 68.78)).validate(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(errVague, contains('По одному городу курьер не найдёт'));
    expect(errWithLandmark, isNull);
    expect(errWithPoint, isNull);
  });
}
