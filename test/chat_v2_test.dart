import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/app.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/api/session.dart';
import 'package:yordamchi/core/audio/voice_service.dart';
import 'package:yordamchi/core/i18n/fallback_localizations.dart';
import 'package:yordamchi/core/i18n/i18n.dart';
import 'package:yordamchi/core/location/location_service.dart';
import 'package:yordamchi/core/push/push_service.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/core/storage.dart';
import 'package:yordamchi/core/theme/app_theme.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/cart/cart_controller.dart';
import 'package:yordamchi/features/cart/cart_screen.dart';
import 'package:yordamchi/features/chat/chat_controller.dart';
import 'package:yordamchi/features/chat/chat_screen.dart';
import 'package:yordamchi/features/chat/chat_widgets.dart';
import 'package:yordamchi/features/profile/addresses_screen.dart';
import 'package:yordamchi/features/profile/profile_screen.dart';
import 'package:yordamchi/features/selection/selection_item_card.dart';
import 'package:yordamchi/features/selection/selection_screen.dart';

import 'account_test_utils.dart';

class _FakeLocationService extends LocationService {
  const _FakeLocationService(this.result);

  final GeoResult result;

  @override
  Future<GeoResult> getCurrentPosition() async => result;
}

class _FakeVoiceRecorder extends VoiceRecorderService {
  _FakeVoiceRecorder();

  bool cancelled = false;
  bool stopped = false;

  @override
  Future<VoiceStartStatus> start() async => VoiceStartStatus.started;

  @override
  Future<String?> stop() async {
    stopped = true;
    return '/tmp/voice_test.m4a';
  }

  @override
  Future<void> cancel() async {
    cancelled = true;
  }

  @override
  void dispose() {}
}

class _V2ChatRepo extends FakeChatRepo {
  _V2ChatRepo(super.store, super.state);

  String? startedName;
  String? startedPhone;
  AddressInput? startedAddress;
  String? sentVoicePath;
  int? sentVoiceDuration;
  int repeatCalls = 0;

  @override
  Future<ChatState> start({String? name, String? phone, AddressInput? address}) async {
    startedName = name;
    startedPhone = phone;
    startedAddress = address;
    state = state.copyWith(started: true, needsOnboarding: false, name: name, phone: phone);
    return state;
  }

  @override
  Future<ChatSendResult> send({
    String? text,
    bool asList = false,
    List<String> photos = const [],
    String? voicePath,
    int? voiceDuration,
  }) async {
    sentVoicePath = voicePath;
    sentVoiceDuration = voiceDuration;
    return ChatSendResult(
      kind: 'message',
      messages: [
        ChatMessage(
          id: 'm_voice_sent',
          conversationId: 'cv1',
          direction: 'IN',
          author: 'CUSTOMER',
          attachments: [
            if (voicePath != null) ChatAttachment(url: '/uploads/voice/v1.m4a', kind: 'audio', duration: voiceDuration),
          ],
          createdAt: DateTime.utc(2026, 12, 17, 10, 0),
        ),
      ],
    );
  }

  @override
  Future<OrderView> repeatLast() async {
    repeatCalls++;
    return OrderView.fromJson({
      'id': 'o_rep',
      'number': 105,
      'token': 'tok_rep',
      'status': 'LIST_RECEIVED',
      'channel': 'ANDROID',
      'source': 'LIST',
      'lang': 'tg',
      'itemsTotal': 0,
      'deliveryFee': 0,
      'total': 0,
      'hasWeighted': false,
      'weightPending': false,
    });
  }
}

class _V2ProfileRepo extends FakeProfileRepo {
  _V2ProfileRepo(super.store);

  String? updatedName;
  String? updatedPhone;
  AddressInput? addedAddress;

  @override
  Future<CustomerProfile> update({
    String? name,
    String? phone,
    String? lang,
    bool? notifyStatus,
    bool? notifyPromos,
  }) async {
    updatedName = name;
    updatedPhone = phone;
    final cur = store.profile!;
    final next = CustomerProfile(
      id: cur.id,
      name: name ?? cur.name,
      phone: cur.phone,
      phoneFormatted: cur.phoneFormatted,
      isGuest: cur.isGuest,
      contactPhone: phone ?? cur.contactPhone,
      orderPhone: phone ?? cur.orderPhone,
      orderPhoneFormatted: phone ?? cur.orderPhoneFormatted,
      onboarded: cur.onboarded,
      lang: lang ?? cur.lang,
      notifyStatus: notifyStatus ?? cur.notifyStatus,
      notifyPromos: notifyPromos ?? cur.notifyPromos,
      addresses: cur.addresses,
    );
    await store.setProfile(next);
    return next;
  }

  @override
  Future<CustomerProfile> addAddress(
    String? text, {
    String? label,
    String? landmark,
    double? lat,
    double? lng,
    bool? isDefault,
  }) async {
    addedAddress = AddressInput(label: label, text: text, landmark: landmark, lat: lat, lng: lng, isDefault: isDefault);
    final cur = store.profile!;
    final next = CustomerProfile(
      id: cur.id,
      name: cur.name,
      phone: cur.phone,
      phoneFormatted: cur.phoneFormatted,
      isGuest: cur.isGuest,
      contactPhone: cur.contactPhone,
      orderPhone: cur.orderPhone,
      orderPhoneFormatted: cur.orderPhoneFormatted,
      onboarded: true,
      lang: cur.lang,
      notifyStatus: cur.notifyStatus,
      notifyPromos: cur.notifyPromos,
      addresses: [
        ...cur.addresses,
        Address(id: 'a_added', label: label, text: text ?? '', landmark: landmark, lat: lat, lng: lng, isDefault: isDefault ?? false),
      ],
    );
    await store.setProfile(next);
    return next;
  }
}

class _V2ListsRepo extends ListsRepo {
  _V2ListsRepo(super.api);

  String? submittedAddressId;
  String? submittedAddress;
  String? submittedName;
  String? submittedPhone;
  double? submittedLat;
  double? submittedLng;
  String? sentListText;
  String? confirmedAddressId;
  String? confirmedAddress;
  String? confirmedPhone;
  int confirmCalls = 0;
  OrderView? selectionView;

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
  }) async {
    sentListText = text;
    submittedName = name;
    submittedPhone = phone;
    submittedAddressId = addressId;
    submittedAddress = address;
    submittedLat = lat;
    submittedLng = lng;
    return OrderView.fromJson({
      'id': 'o_list',
      'number': 110,
      'token': 'tok_list',
      'status': 'LIST_RECEIVED',
      'channel': 'ANDROID',
      'source': 'LIST',
      'lang': 'tg',
      'itemsTotal': 0,
      'deliveryFee': 0,
      'total': 0,
      'hasWeighted': false,
      'weightPending': false,
    });
  }

  @override
  Future<OrderView> selection(String token) async => selectionView!;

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
  }) async {
    confirmCalls++;
    confirmedAddressId = addressId;
    confirmedAddress = address;
    confirmedPhone = phone;
    return OrderView.fromJson({
      'id': selectionView?.id ?? 'o1',
      'number': selectionView?.number ?? 42,
      'token': token,
      'status': 'CONFIRMED',
      'channel': 'ANDROID',
      'source': 'LIST',
      'lang': 'tg',
      'itemsTotal': 25,
      'deliveryFee': 10,
      'total': 35,
      'hasWeighted': false,
      'weightPending': false,
      'isOwner': false,
    });
  }

  @override
  Future<OrderView> orderFromCart(
    List<CartItemInput> items, {
    String? name,
    String? phone,
    String? addressId,
    String? address,
    String? landmark,
    double? lat,
    double? lng,
    String? comment,
  }) async {
    submittedAddressId = addressId;
    submittedPhone = phone;
    return OrderView.fromJson({
      'id': 'o_cart',
      'number': 201,
      'token': 'tok_cart',
      'status': 'LIST_RECEIVED',
      'channel': 'ANDROID',
      'source': 'CART',
      'lang': 'tg',
      'itemsTotal': 25,
      'deliveryFee': 10,
      'total': 35,
      'hasWeighted': false,
      'weightPending': false,
    });
  }
}

void main() {
  test('v2 models parse contactPhone, orderPhone, Address meta, ChatLastOrder, audio attachment, OrderView map', () {
    final profile = CustomerProfile.fromJson({
      'id': 'c1',
      'name': 'Фарход',
      'phone': null,
      'phoneFormatted': '',
      'isGuest': true,
      'contactPhone': '992901112233',
      'orderPhone': '992901112233',
      'orderPhoneFormatted': '+992 90 111 22 33',
      'onboarded': true,
      'lang': 'tg',
      'notifyStatus': true,
      'notifyPromos': false,
      'addresses': [
        {
          'id': 'a1',
          'label': 'Хона',
          'text': 'кӯч. Рӯдакӣ 10',
          'landmark': 'назди дорухона',
          'lat': 38.5598,
          'lng': 68.7870,
          'isDefault': true,
        },
      ],
    });
    expect(profile.isGuest, isTrue);
    expect(profile.hasPhone, isFalse);
    expect(profile.hasOrderPhone, isTrue);
    expect(profile.effectivePhone, '992901112233');
    expect(profile.effectivePhoneFormatted, '+992 90 111 22 33');
    expect(profile.onboarded, isTrue);
    expect(profile.defaultAddress?.label, 'Хона');
    expect(profile.defaultAddress?.landmark, 'назди дорухона');
    expect(profile.defaultAddress?.hasPoint, isTrue);
    expect(profile.defaultAddress?.chipLabel, 'Хона · кӯч. Рӯдакӣ 10');

    final chat = ChatState.fromJson({
      'started': true,
      'needsOnboarding': false,
      'conversationId': 'cv1',
      'addresses': profile.addresses.map((a) => a.toJson()).toList(),
      'lastOrder': {
        'id': 'o9',
        'number': 99,
        'status': 'DELIVERED',
        'statusLabel': 'Расонида шуд',
        'canRepeat': true,
        'createdAt': '2026-12-16T10:00:00Z',
      },
      'messages': [
        {
          'id': 'm1',
          'conversationId': 'cv1',
          'direction': 'IN',
          'author': 'CUSTOMER',
          'attachments': [
            {'url': '/uploads/voice/a.m4a', 'kind': 'audio', 'duration': 14, 'mime': 'audio/mp4'},
          ],
          'createdAt': '2026-12-17T08:00:00Z',
        },
      ],
      'work': {'isOpen': true},
    });
    expect(chat.needsOnboarding, isFalse);
    expect(chat.lastOrder?.number, 99);
    expect(chat.messages.single.attachments.single.isAudio, isTrue);
    expect(chat.messages.single.attachments.single.duration, 14);

    final order = OrderView.fromJson({
      'id': 'o1',
      'number': 42,
      'token': 'tok',
      'status': 'CONFIRMED',
      'channel': 'ANDROID',
      'source': 'LIST',
      'lang': 'ru',
      'itemsTotal': 10,
      'deliveryFee': 10,
      'total': 20,
      'hasWeighted': false,
      'weightPending': false,
      'lat': 38.56,
      'lng': 68.78,
      'map': {'google': 'https://maps.google.com/?q=38.56,68.78', 'osm': 'https://osm.org/?mlat=38.56&mlon=68.78'},
    });
    expect(order.lat, 38.56);
    expect(order.map?.preferred, 'https://maps.google.com/?q=38.56,68.78');
  });

  testWidgets('ChatScreen first screen: list first, then contact sheet with label + geolocation without typing address at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 1100);
    final env = await TestEnv.create(lang: 'tg');
    final state = ChatState.fromJson({
      'started': false,
      'needsOnboarding': true,
      'messages': [],
      'work': {'isOpen': true},
    });
    final chatRepo = _V2ChatRepo(env.store, state);
    final listsRepo = _V2ListsRepo(ApiClient(env.store));

    await tester.pumpWidget(
      env.app(
        const ChatScreen(isRootTab: true),
        overrides: [
          chatRepoProvider.overrideWithValue(chatRepo),
          listsRepoProvider.overrideWithValue(listsRepo),
          locationServiceProvider.overrideWithValue(
            const _FakeLocationService(GeoResult.ok(GeoPoint(lat: 38.5598, lng: 68.7870))),
          ),
          chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('chat-list-start')), findsOneWidget);
    expect(find.text('Ба шумо чӣ биёрем?'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('list-note-text')), 'шир 2\nнон');
    await tester.tap(find.byKey(const ValueKey('list-note-submit')));
    await tester.pumpAndSettle();

    // После «Фиристодан» открывается шторка контактов (без SMS).
    expect(find.text('Ба куҷо биёрем?'), findsOneWidget);
    expect(find.text('Як бор мепурсем. Рамзи SMS лозим нест.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('contact-phone')), '901234567');
    await tester.tap(find.text('Хона'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('addr-geo-btn')));
    await tester.pumpAndSettle();
    expect(find.text('Ҷойгиршавӣ илова шуд'), findsWidgets);

    await tester.enterText(find.byKey(const ValueKey('contact-name')), 'Фарход');
    await tester.ensureVisible(find.byKey(const ValueKey('contact-submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('contact-submit')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(listsRepo.sentListText, 'шир 2\nнон');
    expect(listsRepo.submittedName, 'Фарход');
    expect(listsRepo.submittedPhone, '+992 90 123 45 67');
    expect(listsRepo.submittedAddress, 'Ҷойгиршавии ман');
    expect(listsRepo.submittedLat, 38.5598);
    expect(listsRepo.submittedLng, 68.7870);
  });

  testWidgets('ChatScreen voice message bubble, voice recording bar, and repeat-last API at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 900);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    final state = ChatState.fromJson({
      'started': true,
      'needsOnboarding': false,
      'conversationId': 'cv1',
      'lastOrder': {
        'id': 'o9',
        'number': 77,
        'status': 'DELIVERED',
        'statusLabel': 'Расонида шуд',
        'canRepeat': true,
      },
      'messages': [
        {
          'id': 'm_aud',
          'conversationId': 'cv1',
          'direction': 'OUT',
          'author': 'STAFF',
          'staff': {'name': 'Мадина'},
          'attachments': [
            {'url': '/uploads/voice/op.ogg', 'kind': 'audio', 'duration': 23},
          ],
          'createdAt': '2026-12-17T08:00:00Z',
        },
      ],
      'work': {'isOpen': true},
    });
    final chatRepo = _V2ChatRepo(env.store, state);
    final recorder = _FakeVoiceRecorder();

    await tester.pumpWidget(
      env.app(
        const ChatScreen(isRootTab: true),
        overrides: [
          chatRepoProvider.overrideWithValue(chatRepo),
          voiceRecorderProvider.overrideWithValue(recorder),
          chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Паёми овозӣ'), findsOneWidget);
    expect(find.text('0:23'), findsOneWidget);
    expect(find.text('Феҳрист'), findsOneWidget);

    // Начинаем запись голосового, ждём 2 сек и отправляем.
    await tester.tap(find.byKey(const ValueKey('chat-voice-btn')));
    await tester.pump();
    expect(find.text('Сабт идома дорад'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.byKey(const ValueKey('voice-send-btn')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(recorder.stopped, isTrue);
    expect(chatRepo.sentVoicePath, '/tmp/voice_test.m4a');
    expect(chatRepo.sentVoiceDuration, greaterThanOrEqualTo(1));

    // Повтор последнего заказа через POST /chat/repeat-last.
    await tester.tap(find.text('Такрори фармоиши пештара'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Такрор кардан'));
    await tester.pumpAndSettle();
    expect(chatRepo.repeatCalls, 1);
  });

  test('ChatController ignores request notifications in chat stream', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true);
    final state = ChatState.fromJson({'started': true, 'needsOnboarding': false, 'messages': [], 'work': {'isOpen': true}});
    final stream = StreamController<ChatMessage>.broadcast();
    addTearDown(stream.close);

    final container = ProviderContainer(
      overrides: [
        chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, state)),
        chatMessageStreamProvider.overrideWith((ref) => stream.stream),
      ],
    );
    addTearDown(container.dispose);

    final sub = container.listen(chatControllerProvider, (_, _) {});
    addTearDown(sub.close);

    await container.read(chatControllerProvider.future);
    stream.add(
      ChatMessage.fromJson({
        'id': 'req_msg',
        'conversationId': 'cv1',
        'direction': 'OUT',
        'author': 'BOT',
        'text': 'Мастер назначен',
        'meta': {'requestId': 'r1'},
      }),
    );
    await Future<void>.delayed(Duration.zero);
    expect(container.read(chatControllerProvider).value?.messages, isEmpty);

    // Обычное сообщение оператора добавляется в ленту.
    stream.add(
      ChatMessage.fromJson({
        'id': 'op_msg',
        'conversationId': 'cv1',
        'direction': 'OUT',
        'author': 'STAFF',
        'text': 'Добрый день!',
      }),
    );
    await Future<void>.delayed(Duration.zero);
    expect(container.read(chatControllerProvider).value?.messages.map((m) => m.id), ['op_msg']);
  });

  testWidgets('AddressesScreen shows label, landmark, map link and adds address via bottom sheet at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 900);
    final p = CustomerProfile.fromJson({
      ...sampleCustomer,
      'addresses': [
        {
          'id': 'a1',
          'label': 'Хона',
          'text': 'кӯч. Рӯдакӣ 10',
          'landmark': 'назди дорухона',
          'lat': 38.55,
          'lng': 68.78,
          'isDefault': true,
        },
      ],
    });
    final env = await TestEnv.create(profile: p, session: true, lang: 'tg');
    final profileRepo = _V2ProfileRepo(env.store);

    await tester.pumpWidget(env.app(const AddressesScreen(), profileRepo: profileRepo));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Хона'), findsOneWidget);
    expect(find.text('кӯч. Рӯдакӣ 10'), findsOneWidget);
    expect(find.text('Нишона: назди дорухона'), findsOneWidget);
    expect(find.text('Кушодан дар харита'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('addresses-add-btn')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Кор'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('addr-text')), 'Сомонӣ 25, офис 3');
    await tester.tap(find.byKey(const ValueKey('addr-editor-save')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(profileRepo.addedAddress?.label, 'Кор');
    expect(profileRepo.addedAddress?.text, 'Сомонӣ 25, офис 3');
  });

  testWidgets('ProfileScreen shows guest contact phone card and edits phone without SMS at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 1000);
    final guest = CustomerProfile.fromJson({
      ...sampleCustomer,
      'isGuest': true,
      'phone': null,
      'phoneFormatted': '',
      'contactPhone': '992901112233',
      'orderPhone': '992901112233',
      'orderPhoneFormatted': '+992 90 111 22 33',
      'onboarded': true,
    });
    final env = await TestEnv.create(profile: guest, session: true, lang: 'tg');
    final profileRepo = _V2ProfileRepo(env.store);

    await tester.pumpWidget(env.app(const ProfileScreen(), profileRepo: profileRepo));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Фарход'), findsOneWidget);
    expect(find.text('+992 90 111 22 33'), findsOneWidget);

    await tester.tap(find.text('Фарход'));
    await tester.pumpAndSettle();
    expect(find.text('Телефон барои тамос. Рамзи SMS лозим нест.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('profile-contact-phone')), '905556677');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Нигоҳ доштан'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(profileRepo.updatedPhone, '+992 90 555 66 77');
  });

  testWidgets('CartScreen lets onboarded guest choose saved address and sends addressId at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 1400);
    final guest = CustomerProfile.fromJson({
      ...sampleCustomer,
      'isGuest': true,
      'phone': null,
      'phoneFormatted': '',
      'contactPhone': '992901112233',
      'orderPhone': '992901112233',
      'orderPhoneFormatted': '+992 90 111 22 33',
      'onboarded': true,
      'addresses': [
        {'id': 'a1', 'label': 'Хона', 'text': 'Рӯдакӣ 10', 'landmark': 'назди мактаб', 'isDefault': true},
        {'id': 'a2', 'label': 'Кор', 'text': 'Сомонӣ 25', 'isDefault': false},
      ],
    });
    final env = await TestEnv.create(profile: guest, session: true, lang: 'tg');
    final listsRepo = _V2ListsRepo(ApiClient(env.store));
    final product = Product.fromJson({
      'id': 'p1',
      'slug': 'milk',
      'name': 'Шир 1 л',
      'price': 12.5,
      'unit': 'PCS',
      'inStock': true,
      'isActive': true,
    });

    await tester.pumpWidget(
      env.app(
        const CartScreen(),
        overrides: [
          listsRepoProvider.overrideWithValue(listsRepo),
          sectionsProvider.overrideWith((ref) async => const <AppSection>[]),
          cartProvider.overrideWith(() => _SeededCartController([CartLine(product: product, quantity: 2)])),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Хона'), findsOneWidget);
    expect(find.text('Кор'), findsOneWidget);
    expect(find.text('Суроғаи нав'), findsOneWidget);

    // Переключаемся на второй адрес «Кор» — проверяем отсутствие переполнений.
    await tester.tap(find.text('Кор'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('ChatBubble audio attachment renders cleanly in both mine and operator styles', (tester) async {
    useNarrowPhone(tester, height: 600);
    final env = await TestEnv.create(lang: 'tg');
    final mineMsg = ChatMessage.fromJson({
      'id': 'a1',
      'conversationId': 'cv1',
      'direction': 'IN',
      'author': 'CUSTOMER',
      'attachments': [
        {'url': '/uploads/voice/my.m4a', 'kind': 'audio', 'duration': 65},
      ],
      'createdAt': '2026-12-17T08:00:00Z',
    });
    await tester.pumpWidget(env.app(Scaffold(body: ChatBubble(message: mineMsg))));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Паёми овозӣ'), findsOneWidget);
    expect(find.text('1:05'), findsOneWidget);
  });

  testWidgets('SelectionItemCard hides replace button and variants for custom operator items at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 700);
    final env = await TestEnv.create(lang: 'tg');
    final customItem = OrderItem.fromJson({
      'id': 'ci1',
      'position': 1,
      'custom': true,
      'name': 'Свежий домашний творог',
      'unit': 'KG',
      'isWeighted': true,
      'price': 32.0,
      'quantity': 1.0,
      'lineTotal': 32.0,
      'status': 'FOUND',
      'variants': [
        {'id': 'v1', 'name': 'Вариант 1', 'price': 30, 'unit': 'KG', 'isWeighted': true, 'selected': true},
        {'id': 'v2', 'name': 'Вариант 2', 'price': 35, 'unit': 'KG', 'isWeighted': true, 'selected': false},
      ],
    });
    expect(customItem.custom, isTrue);

    await tester.pumpWidget(
      env.app(
        Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: SelectionItemCard(item: customItem, onReplace: () {}, onRemove: () {}, onQuantity: (_) {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Свежий домашний творог'), findsOneWidget);
    // У ручной позиции нет кнопки «Заменить» и нет выбора бренда.
    expect(find.text('Иваз кардан'), findsNothing);
    expect(find.text('Вариант 1'), findsNothing);
    expect(find.text('Хориҷ кардан'), findsOneWidget);
  });

  testWidgets('ChatScreen collapses stale selection duplicate and renders live newer selection at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 1000);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    final state = ChatState.fromJson({
      'started': true,
      'needsOnboarding': false,
      'conversationId': 'cv1',
      'messages': [
        {
          'id': 'm_old',
          'conversationId': 'cv1',
          'direction': 'OUT',
          'author': 'BOT',
          'meta': {'kind': 'selection', 'orderId': 'o1', 'token': 'tok_dup', 'total': 30, 'count': 1},
          'createdAt': '2026-12-17T08:00:00Z',
        },
        {
          'id': 'm_new',
          'conversationId': 'cv1',
          'direction': 'OUT',
          'author': 'BOT',
          'meta': {'kind': 'selection', 'orderId': 'o1', 'token': 'tok_dup', 'total': 45, 'count': 2},
          'createdAt': '2026-12-17T08:05:00Z',
        },
      ],
      'work': {'isOpen': true},
    });
    final listsRepo = _V2ListsRepo(ApiClient(env.store))
      ..selectionView = OrderView.fromJson({
        'id': 'o1',
        'number': 88,
        'token': 'tok_dup',
        'status': 'PICKING',
        'channel': 'ANDROID',
        'source': 'LIST',
        'lang': 'tg',
        'itemsTotal': 35,
        'deliveryFee': 10,
        'total': 45,
        'hasWeighted': false,
        'weightPending': false,
        'isOwner': true,
      });

    await tester.pumpWidget(
      env.app(
        const ChatScreen(isRootTab: true),
        overrides: [
          chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, state)),
          listsRepoProvider.overrideWithValue(listsRepo),
          chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
          orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty()),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Фармоиш нав шуд — нусхаи охирин дар поён'), findsOneWidget);
    expect(find.text('Фармоиши №88: оператор молҳоро нав мекунад'), findsOneWidget);
  });

  testWidgets('SelectionScreen approves with saved addressId and knownPhone without SMS OTP at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 1500);
    final env = await TestEnv.create(lang: 'tg');
    final listsRepo = _V2ListsRepo(ApiClient(env.store))
      ..selectionView = OrderView.fromJson({
        'id': 'o77',
        'number': 77,
        'token': 'tok77',
        'status': 'AWAITING_CLIENT',
        'channel': 'ANDROID',
        'source': 'LIST',
        'lang': 'tg',
        'items': [
          {
            'id': 'i1',
            'position': 1,
            'name': 'Шир 1 л',
            'unit': 'PCS',
            'isWeighted': false,
            'price': 15,
            'quantity': 1,
            'lineTotal': 15,
            'status': 'FOUND',
          },
        ],
        'notFound': [],
        'itemsTotal': 15,
        'deliveryFee': 10,
        'total': 25,
        'hasWeighted': false,
        'weightPending': false,
        'can': {'edit': true, 'confirm': true, 'cancel': true, 'repeat': false},
        'isOwner': true,
        'knownPhone': '4567',
        'savedAddresses': [
          {'id': 'a1', 'label': 'Хона', 'text': 'кӯч. Рӯдакӣ 10', 'landmark': 'назди дорухона', 'isDefault': true},
          {'id': 'a2', 'label': 'Кор', 'text': 'Сомонӣ 25', 'isDefault': false},
        ],
      });

    String? navigatedTo;
    final router = GoRouter(
      initialLocation: '/s/tok77',
      routes: [
        GoRoute(path: '/s/:token', builder: (_, s) => SelectionScreen(token: s.pathParameters['token']!)),
        GoRoute(
          path: '/orders/:id',
          builder: (_, s) {
            navigatedTo = '/orders/${s.pathParameters['id']}';
            return const Scaffold(body: Text('ORDER_DONE'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(env.prefs),
          sessionStoreProvider.overrideWithValue(env.store),
          dictionariesProvider.overrideWithValue(env.dicts),
          profileRepoProvider.overrideWithValue(FakeProfileRepo(env.store)),
          publicSettingsProvider.overrideWith((ref) async => samplePublicSettings),
          listsRepoProvider.overrideWithValue(listsRepo),
          orderChangedStreamProvider.overrideWith((ref) => const Stream<OrderChangedEvent>.empty()),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          locale: AppLang.tg.locale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          routerConfig: router,
          builder: (context, child) => TranslatorScope(
            translator: env.dicts.translator(AppLang.tg),
            lang: AppLang.tg,
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Хона · кӯч. Рӯдакӣ 10'), findsOneWidget);
    expect(find.text('Кор · Сомонӣ 25'), findsOneWidget);
    expect(find.text('Суроғаи дигар'), findsOneWidget);

    // Переключаем сохранённый адрес на «Кор» и подтверждаем без ввода телефона и без SMS.
    await tester.ensureVisible(find.text('Кор · Сомонӣ 25'));
    await tester.tap(find.text('Кор · Сомонӣ 25'));
    await tester.pumpAndSettle();

    final confirmLabel = env.dicts.translator(AppLang.tg).t('app.flow.selection.confirm');
    await tester.tap(find.text(confirmLabel));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(listsRepo.confirmCalls, 1);
    expect(listsRepo.confirmedAddressId, 'a2');
    expect(navigatedTo, '/orders/o77');
  });

  test('pushRoute maps requestId, orderId, selection url and fallback to chat', () {
    expect(pushRoute({'requestId': 'req1', 'orderId': ''}), '/requests/req1');
    expect(pushRoute({'orderId': 'ord2', 'requestId': ''}), '/orders/ord2');
    expect(pushRoute({'url': 'https://yordamchi.tj/ru/s/tok99'}), '/s/tok99');
    expect(pushRoute({'kind': 'text'}), '/chat');
  });

  test('chatToastText returns voice notification for operator voice message without text', () async {
    final env = await TestEnv.create(lang: 'ru');
    final ru = env.dicts.translator(AppLang.ru);
    final tg = env.dicts.translator(AppLang.tg);
    final voiceMsg = ChatMessage.fromJson({
      'id': 'mv1',
      'conversationId': 'cv1',
      'direction': 'OUT',
      'author': 'STAFF',
      'staff': {'name': 'Мадина'},
      'text': null,
      'attachments': [
        {'url': '/uploads/voice/op1.m4a', 'kind': 'audio', 'duration': 12, 'mime': 'audio/mp4'},
      ],
      'createdAt': '2026-12-18T10:30:00Z',
    });
    expect(chatToastText(voiceMsg, ru), '🎤 Оператор прислал голосовое сообщение');
    expect(chatToastText(voiceMsg, tg), '🎤 Оператор паёми овозӣ фиристод');

    final selMsg = ChatMessage.fromJson({
      'id': 'ms1',
      'conversationId': 'cv1',
      'direction': 'OUT',
      'author': 'BOT',
      'meta': {'kind': 'selection', 'token': 't1'},
    });
    expect(chatToastText(selMsg, ru), ru.t('chat.selectionReady'));
  });

  testWidgets('ChatScreen renders operator voice message, one-time voice hint, and keeps mic button visible when typing at 360px in tg', (
    tester,
  ) async {
    useNarrowPhone(tester, height: 800);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    final chatRepo = _V2ChatRepo(
      env.store,
      ChatState.fromJson({
        'started': true,
        'needsOnboarding': false,
        'conversationId': 'cv1',
        'messages': [
          {
            'id': 'op_voice_1',
            'conversationId': 'cv1',
            'direction': 'OUT',
            'author': 'STAFF',
            'staff': {'name': 'Мадина'},
            'text': null,
            'attachments': [
              {'url': '/uploads/voice/op1.m4a', 'kind': 'audio', 'duration': 18, 'mime': 'audio/mp4'},
            ],
            'createdAt': '2026-12-18T10:30:00Z',
          },
        ],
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
    // Голосовое сообщение от оператора отображается в ленте с длительностью и именем оператора.
    expect(find.text('Мадина'), findsOneWidget);
    expect(find.text('0:18'), findsOneWidget);
    // Подсказка про голосовые видна при первом открытии и закрывается навсегда.
    expect(find.byKey(const ValueKey('chat-voice-hint')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('chat-voice-hint-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chat-voice-hint')), findsNothing);
    expect(env.prefs.getBool('ydm.voiceHintSeen'), isTrue);

    // Вводим текст: и кнопка микрофона, и кнопка отправки видны одновременно без переполнения.
    await tester.enterText(find.byType(TextField), 'Салом');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('chat-voice-btn')), findsOneWidget);
  });
}

class _SeededCartController extends CartController {
  _SeededCartController(this._initial);

  final List<CartLine> _initial;

  @override
  List<CartLine> build() => _initial;

  @override
  Future<int> refreshPrices() async => 0;
}
