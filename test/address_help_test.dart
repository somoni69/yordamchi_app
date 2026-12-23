import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/catalog/section_screen.dart';
import 'package:yordamchi/features/chat/chat_screen.dart';
import 'package:yordamchi/features/chat/chat_widgets.dart';
import 'package:yordamchi/features/orders/order_screen.dart';
import 'package:yordamchi/features/requests/address_help_view.dart';
import 'package:yordamchi/features/requests/request_screen.dart';
import 'package:yordamchi/features/requests/requests_screen.dart';

import 'account_test_utils.dart';

Map<String, dynamic> _addressSectionJson() => {
  'id': 'sec_addr',
  'slug': 'pomosh-s-adresom',
  'name': 'Кӯмак бо суроға',
  'subtitle': 'Ман дар куҷоям ё ҷойро чӣ тавр ёфтан',
  'icon': 'map-pin',
  'kind': 'REQUEST',
  'form': 'ADDRESS',
  'categories': [],
};

Map<String, dynamic> _addressRequestJson({
  String status = 'ANSWERED',
  bool withAnswer = true,
  bool canReply = true,
  bool canCancel = false,
  String? replyNote,
}) => {
  'id': 'req_addr_1',
  'number': 612,
  'form': 'ADDRESS',
  'status': status,
  'statusLabel': status == 'ANSWERED'
      ? 'Суроға фиристода шуд'
      : status == 'IN_PROGRESS'
          ? 'Дар кор'
          : 'Нав',
  'section': {'id': 'sec_addr', 'slug': 'pomosh-s-adresom', 'name': 'Кӯмак бо суроға', 'icon': 'map-pin'},
  'category': null,
  'addressKind': 'FIND_PLACE',
  'destination': 'Дорухонаи «Шифо» дар Рӯдакӣ',
  'description': 'Дар назди боғи марказӣ',
  'photos': [],
  'address': null,
  'landmark': null,
  'lat': 38.5598,
  'lng': 68.7870,
  'contactName': 'Фарход',
  'phone': '+992 90 123 45 67',
  'answer': withAnswer
      ? {
          'address': 'хиёбони Рӯдакӣ 45, Душанбе',
          'landmark': 'рӯ ба рӯи донишгоҳ',
          'note': 'Аз истгоҳ 50 метр ба рост',
          'lat': 38.5601,
          'lng': 68.7882,
          'links': {
            'dgis': 'https://2gis.ru/geo/68.7882,38.5601?m=68.7882,38.5601/17',
            'google': 'https://www.google.com/maps?q=38.5601,68.7882',
            'osm': 'https://www.openstreetmap.org/?mlat=38.5601&mlon=68.7882',
          },
          'mapUrl': 'https://maps.example.com/shifo',
          'at': '2026-12-18T05:10:00Z',
        }
      : null,
  'canCancel': canCancel,
  'canReply': canReply,
  'history': [
    {'status': 'NEW', 'label': 'Дархост қабул шуд', 'at': '2026-12-18T05:00:00Z'},
    if (withAnswer) {'status': 'ANSWERED', 'label': 'Суроға фиристода шуд', 'at': '2026-12-18T05:10:00Z'},
    if (replyNote != null)
      {'status': 'IN_PROGRESS', 'label': 'Дар кор', 'note': replyNote, 'at': '2026-12-18T05:15:00Z'},
  ],
  'createdAt': '2026-12-18T05:00:00Z',
  'updatedAt': '2026-12-18T05:10:00Z',
};

class _FakeAddressRequestsRepo extends RequestsRepo {
  _FakeAddressRequestsRepo(super.api, {this.detail, this.items = const []});

  ServiceRequest? detail;
  List<RequestListItem> items;
  Map<String, Object?>? lastCreated;
  Map<String, Object?>? lastReply;

  @override
  Future<ServiceRequest> create({
    required String section,
    String? categoryId,
    AddressKind? addressKind,
    String? destination,
    String description = '',
    String? address,
    String? landmark,
    double? lat,
    double? lng,
    String? preferredTime,
    required String name,
    required String phone,
    List<String> photos = const [],
  }) async {
    lastCreated = {
      'section': section,
      'addressKind': addressKind?.api,
      'destination': destination?.trim(),
      'description': description.trim(),
      'landmark': landmark?.trim(),
      'name': name.trim(),
      'phone': phone,
    };
    return detail ?? ServiceRequest.fromJson(_addressRequestJson(status: 'NEW', withAnswer: false, canReply: false, canCancel: true));
  }

  @override
  Future<RequestListPage> list({int page = 1}) async => RequestListPage(items: items, total: items.length, page: 1, pages: 1);

  @override
  Future<ServiceRequest> get(String id) async => detail ?? ServiceRequest.fromJson(_addressRequestJson());

  @override
  Future<ServiceRequest> reply(String id, {required String text, double? lat, double? lng}) async {
    lastReply = {'id': id, 'text': text.trim(), 'lat': lat, 'lng': lng};
    detail = ServiceRequest.fromJson(_addressRequestJson(status: 'IN_PROGRESS', withAnswer: true, canReply: false, replyNote: text.trim()));
    return detail!;
  }
}

class _FakePlacesRepo extends PlacesRepo {
  _FakePlacesRepo(super.api, {required this.metaData, required this.placesList});

  final PlacesMeta metaData;
  final List<Place> placesList;

  @override
  Future<PlacesMeta> meta({String? lang}) async => metaData;

  @override
  Future<PlaceListPage> list({String? q, String? category, String? district, int page = 1, String? lang}) async {
    final filtered = placesList.where((p) {
      if (category != null && category.isNotEmpty && p.category != category) return false;
      if (district != null && district.isNotEmpty && p.district != district) return false;
      if (q != null && q.isNotEmpty && !p.name.toLowerCase().contains(q.toLowerCase())) return false;
      return true;
    }).toList();
    return PlaceListPage(items: filtered, total: filtered.length, page: 1, pages: 1);
  }
}

class _FakeListsRepoForOrder extends ListsRepo {
  _FakeListsRepoForOrder(super.api, this._order);

  final OrderView _order;

  @override
  Future<OrderView> order(String id) async => _order;
}

class _FakeChatRepoForAddress extends ChatRepo {
  _FakeChatRepoForAddress(super.api, this._state);

  final ChatState _state;

  @override
  Future<ChatState> get() async => _state;
}

void main() {
  testWidgets('SectionScreen with ADDRESS form renders AddressHelpView, submits WHERE_AM_I, and shows PlacesSearch at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 2000);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    final section = SectionDetail.fromJson(_addressSectionJson());
    final reqRepo = _FakeAddressRequestsRepo(ApiClient(env.store));
    final placesRepo = _FakePlacesRepo(
      ApiClient(env.store),
      metaData: const PlacesMeta(
        total: 1,
        categories: [PlaceCategoryCount(id: 'PHARMACY', name: 'Дорухонаҳо', count: 1)],
        districts: ['Сино', 'Исмоили Сомонӣ'],
      ),
      placesList: [
        Place.fromJson({
          'id': 'pl1',
          'name': 'Дорухонаи «Шифо»',
          'category': 'PHARMACY',
          'categoryLabel': 'Дорухонаҳо',
          'district': 'Сино',
          'address': 'кӯч. Сомонӣ 12',
          'landmark': 'назди бозор',
          'phone': '+992 90 999 88 77',
          'hours': '08:00–22:00',
          'links': {'dgis': 'https://2gis.ru/geo/68.7,38.5', 'google': 'https://www.google.com/maps?q=38.5,68.7', 'osm': 'https://osm.org'},
        }),
      ],
    );

    await tester.pumpWidget(
      env.app(
        const SectionScreen(slug: 'pomosh-s-adresom', initialKind: 'where'),
        overrides: [
          sectionProvider('pomosh-s-adresom').overrideWith((ref) async => section),
          requestsRepoProvider.overrideWithValue(reqRepo),
          placesRepoProvider.overrideWithValue(placesRepo),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(AddressHelpView), findsOneWidget);
    expect(find.text('Дорухонаи «Шифо»'), findsOneWidget);
    expect(find.text('2ГИС'), findsOneWidget);
    expect(find.text('Google Харита'), findsOneWidget);

    // «Наёфтед?» переключает на «Как найти место?» и открывает поле destination.
    await tester.ensureVisible(find.byKey(const ValueKey('places-not-found-btn')));
    await tester.tap(find.byKey(const ValueKey('places-not-found-btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('af-destination')), findsOneWidget);

    // Заполняем «Куда нужно попасть?» и отправляем заявку.
    await tester.enterText(find.byKey(const ValueKey('af-destination')), 'Дармонгоҳи №3');
    await tester.ensureVisible(find.byKey(const ValueKey('af-submit')));
    await tester.tap(find.byKey(const ValueKey('af-submit')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(reqRepo.lastCreated?['section'], 'pomosh-s-adresom');
    expect(reqRepo.lastCreated?['addressKind'], 'FIND_PLACE');
    expect(reqRepo.lastCreated?['destination'], 'Дармонгоҳи №3');
  });

  testWidgets('RequestScreen for ADDRESS shows answer card, map links, and sends "Need more help" reply at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 1800);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    final repo = _FakeAddressRequestsRepo(ApiClient(env.store), detail: ServiceRequest.fromJson(_addressRequestJson()));

    await tester.pumpWidget(
      env.app(
        const RequestScreen(id: 'req_addr_1'),
        overrides: [
          requestsRepoProvider.overrideWithValue(repo),
          requestChangedStreamProvider.overrideWith((ref) => const Stream<RequestChangedEvent>.empty()),
          chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('хиёбони Рӯдакӣ 45, Душанбе'), findsOneWidget);
    expect(find.text('2ГИС'), findsOneWidget);
    expect(find.text('Google Харита'), findsOneWidget);
    expect(find.text('Харита'), findsOneWidget);
    expect(find.textContaining('Суроға фиристода шуд'), findsOneWidget);

    // Нажимаем «Боз ёрӣ лозим» и отправляем уточнение.
    await tester.ensureVisible(find.byKey(const ValueKey('addr-more-help-btn')));
    await tester.tap(find.byKey(const ValueKey('addr-more-help-btn')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('addr-reply-input')), 'Ин лавҳаро намебинам');
    await tester.ensureVisible(find.byKey(const ValueKey('addr-reply-send')));
    await tester.tap(find.byKey(const ValueKey('addr-reply-send')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(repo.lastReply?['text'], 'Ин лавҳаро намебинам');
    expect(find.textContaining('Ин лавҳаро намебинам'), findsOneWidget);
  });

  testWidgets('RequestsScreen renders ADDRESS item with destination and answerAddress at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 900);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    final item = RequestListItem.fromJson({
      'id': 'req_addr_1',
      'number': 612,
      'form': 'ADDRESS',
      'status': 'ANSWERED',
      'statusLabel': 'Суроға фиристода шуд',
      'section': {'slug': 'pomosh-s-adresom', 'name': 'Кӯмак бо суроға', 'icon': 'map-pin'},
      'description': '',
      'addressKind': 'FIND_PLACE',
      'destination': 'Дорухонаи «Шифо»',
      'answerAddress': 'хиёбони Рӯдакӣ 45',
      'createdAt': '2026-12-18T05:00:00Z',
    });
    final repo = _FakeAddressRequestsRepo(ApiClient(env.store), items: [item]);

    await tester.pumpWidget(
      env.app(
        const RequestsScreen(),
        overrides: [
          requestsRepoProvider.overrideWithValue(repo),
          requestChangedStreamProvider.overrideWith((ref) => const Stream<RequestChangedEvent>.empty()),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Ба куҷо: Дорухонаи «Шифо»'), findsOneWidget);
    expect(find.textContaining('Суроға: хиёбони Рӯдакӣ 45'), findsOneWidget);
  });

  testWidgets('ChatBubble renders AddressChatCard for meta.kind == "address" at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 800);
    final env = await TestEnv.create(lang: 'tg');
    final msg = ChatMessage.fromJson({
      'id': 'm_addr_1',
      'conversationId': 'cv1',
      'direction': 'OUT',
      'author': 'BOT',
      'text': 'Суроға ёфт шуд',
      'attachments': [],
      'meta': {
        'kind': 'address',
        'requestId': 'req_addr_1',
        'number': 612,
        'address': 'хиёбони Рӯдакӣ 45',
        'landmark': 'назди донишгоҳ',
        'note': 'аз рост 50м',
        'links': {'dgis': 'https://2gis.ru/geo/68.7,38.5', 'google': 'https://www.google.com/maps?q=38.5,68.7', 'osm': 'https://osm.org'},
      },
      'createdAt': '2026-12-18T05:10:00Z',
    });
    String? opened;

    await tester.pumpWidget(
      env.app(
        Scaffold(
          body: ChatBubble(message: msg, onOpenRequest: (id) => opened = id),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Суроға ёфт шуд · Дархости №612'), findsOneWidget);
    expect(find.text('хиёбони Рӯдакӣ 45'), findsOneWidget);
    expect(find.text('2ГИС'), findsOneWidget);
    expect(find.text('Google Харита'), findsOneWidget);
    await tester.tap(find.text('Кушодани дархост'));
    expect(opened, 'req_addr_1');
  });

  testWidgets('ChatScreen shows "Where am I?" quick pill when addressHelp is enabled at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 800);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    final chatRepo = _FakeChatRepoForAddress(
      ApiClient(env.store),
      ChatState.fromJson({
        'started': true,
        'needsOnboarding': false,
        'conversationId': 'cv1',
        'addressHelp': 'pomosh-s-adresom',
        'messages': [],
      }),
    );

    await tester.pumpWidget(
      env.app(
        const ChatScreen(isRootTab: true),
        overrides: [
          chatRepoProvider.overrideWithValue(chatRepo),
          chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('chat-where-am-i')), findsOneWidget);
    expect(find.text('Ёрӣ бо суроға'), findsOneWidget);
  });

  testWidgets('OrderScreen displays courier phone button when WITH_COURIER at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 1200);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    final order = OrderView.fromJson({
      'id': 'ord_1',
      'number': 77,
      'token': 'tok77',
      'status': 'WITH_COURIER',
      'channel': 'ANDROID',
      'source': 'LIST',
      'lang': 'tg',
      'itemsTotal': 50,
      'deliveryFee': 10,
      'total': 60,
      'hasWeighted': false,
      'weightPending': false,
      'address': 'кӯч. Рӯдакӣ 10',
      'phone': '+992 90 123 45 67',
      'courier': {'name': 'Рустам', 'phone': '+992 93 111 22 33'},
      'timeline': [],
      'can': {'edit': false, 'confirm': false, 'cancel': false, 'repeat': false},
    });

    await tester.pumpWidget(
      env.app(
        const OrderScreen(id: 'ord_1'),
        overrides: [
          listsRepoProvider.overrideWithValue(_FakeListsRepoForOrder(ApiClient(env.store), order)),
          orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty()),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('order-courier-phone')), findsOneWidget);
    expect(find.text('+992 93 111 22 33'), findsOneWidget);
  });
}
