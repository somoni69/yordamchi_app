import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/format/format.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/catalog/section_screen.dart';
import 'package:yordamchi/features/chat/chat_widgets.dart';
import 'package:yordamchi/features/requests/request_form.dart';
import 'package:yordamchi/features/requests/request_screen.dart';
import 'package:yordamchi/features/requests/requests_screen.dart';

import 'account_test_utils.dart';

Map<String, dynamic> _sampleServiceSectionJson() => {
  'id': 'sec_srv',
  'slug': 'uslugi',
  'name': 'Хизматрасонӣ ва устоҳо',
  'subtitle': 'Сантехник, барқчӣ, таъмир',
  'icon': 'wrench',
  'kind': 'REQUEST',
  'form': 'SERVICE',
  'categories': [
    {'id': 'c1', 'slug': 'santehnik', 'name': 'Сантехник', 'isActive': true},
    {'id': 'c2', 'slug': 'elektrik', 'name': 'Барқчӣ', 'isActive': true},
    {'id': 'c3', 'slug': 'sborka-mebeli', 'name': 'Ҷамъоварии мебел', 'isActive': true},
  ],
};

Map<String, dynamic> _sampleRequestJson({
  String status = 'ASSIGNED',
  bool withMaster = true,
  double? finalAmount,
  bool canCancel = false,
  String? cancelReason,
}) => {
  'id': 'req1',
  'number': 507,
  'form': 'SERVICE',
  'status': status,
  'statusLabel': status == 'NEW'
      ? 'Нав'
      : status == 'CANCELLED'
          ? 'Бекор шуд'
          : status == 'DONE'
              ? 'Иҷро шуд'
              : 'Усто таъин шуд',
  'section': {'id': 'sec_srv', 'slug': 'uslugi', 'name': 'Хизматрасонӣ', 'icon': 'wrench'},
  'category': {'id': 'c1', 'name': 'Сантехник'},
  'description': 'Оби кран дар ошхона мечакад',
  'photos': [],
  'address': 'кӯч. Рӯдакӣ 10, ҳуҷ. 5',
  'landmark': 'назди боғ',
  'preferredTime': 'Имрӯз',
  'contactName': 'Фарход',
  'phone': '+992 90 123 45 67',
  'master': withMaster ? {'name': 'Баҳром', 'phone': '+992 91 555 44 33', 'tel': '+992915554433'} : null,
  'visitAt': withMaster ? '2026-12-18T05:00:00Z' : null,
  'visitText': withMaster ? 'фардо соати 10:00' : null,
  'priceNote': 'аз 100 сомонӣ',
  'finalAmount': finalAmount,
  'cancelReason': cancelReason,
  'canCancel': canCancel,
  'history': [
    {'status': 'NEW', 'label': 'Дархост қабул шуд', 'at': '2026-12-17T06:00:00Z'},
    if (status != 'NEW') {'status': status, 'label': 'Усто таъин шуд', 'at': '2026-12-17T06:20:00Z'},
  ],
  'createdAt': '2026-12-17T06:00:00Z',
  'updatedAt': '2026-12-17T06:20:00Z',
};

class _FakeRequestsRepo extends RequestsRepo {
  _FakeRequestsRepo(super.api, {this.detail, this.items = const []});

  ServiceRequest? detail;
  List<RequestListItem> items;
  Map<String, Object?>? lastCreated;
  int cancelCalls = 0;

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
      'categoryId': categoryId,
      'addressKind': addressKind?.api,
      'destination': destination?.trim(),
      'description': description.trim(),
      'address': address?.trim(),
      'landmark': landmark?.trim(),
      'preferredTime': preferredTime,
      'name': name.trim(),
      'phone': phone,
    };
    return detail ?? ServiceRequest.fromJson(_sampleRequestJson(status: 'NEW', withMaster: false, canCancel: true));
  }

  @override
  Future<RequestListPage> list({int page = 1}) async => RequestListPage(items: items, total: items.length, page: 1, pages: 1);

  @override
  Future<ServiceRequest> get(String id) async => detail ?? ServiceRequest.fromJson(_sampleRequestJson());

  @override
  Future<ServiceRequest> cancel(String id, {String? reason}) async {
    cancelCalls++;
    detail = ServiceRequest.fromJson(_sampleRequestJson(status: 'CANCELLED', withMaster: false, canCancel: false, cancelReason: reason));
    return detail!;
  }
}

void main() {
  testWidgets('SectionScreen with SERVICE form renders RequestForm and submits at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 1800);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    final section = SectionDetail.fromJson(_sampleServiceSectionJson());
    final repo = _FakeRequestsRepo(ApiClient(env.store));
    ServiceRequest? created;

    await tester.pumpWidget(
      env.app(
        Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: RequestForm(section: section, onCreated: (r) => created = r),
          ),
        ),
        overrides: [requestsRepoProvider.overrideWithValue(repo)],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Сантехник'), findsOneWidget);
    expect(find.text('Барқчӣ'), findsOneWidget);
    expect(find.text('Ҷамъоварии мебел'), findsOneWidget);

    // Для авторизованного пользователя с подтверждённым телефоном подсказка про SMS скрыта.
    expect(find.text('Тасдиқи рақам бо SMS лозим нест.'), findsNothing);

    // Пустая отправка показывает ошибки валидации и не шлёт запрос.
    await tester.ensureVisible(find.byKey(const ValueKey('rf-submit')));
    await tester.tap(find.byKey(const ValueKey('rf-submit')));
    await tester.pumpAndSettle();
    expect(repo.lastCreated, isNull);
    expect(find.text('Интихоб кунед, кадом хизматрасонӣ лозим аст'), findsOneWidget);

    // Дожидаемся скрытия тоста валидации, чтобы не перекрывал кнопку в нижней части тестового скролла.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // Заполняем категорию, описание и время; имя, телефон и адрес уже подставлены из профиля!
    await tester.tap(find.text('Сантехник'));
    await tester.enterText(find.byKey(const ValueKey('rf-description')), 'Оби кран мечакад');
    await tester.tap(find.text('Имрӯз'));
    await tester.ensureVisible(find.byKey(const ValueKey('rf-submit')));
    await tester.tap(find.byKey(const ValueKey('rf-submit')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(created, isNotNull);
    expect(repo.lastCreated?['section'], 'uslugi');
    expect(repo.lastCreated?['categoryId'], 'c1');
    expect(repo.lastCreated?['preferredTime'], 'Имрӯз');
    expect(repo.lastCreated?['name'], 'Фарход');
    expect(repo.lastCreated?['address'], 'Рудаки 10, кв 5');
  });

  testWidgets('RequestForm: a failed submit scrolls to the first field with an error', (tester) async {
    useNarrowPhone(tester, height: 640);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    final section = SectionDetail.fromJson(_sampleServiceSectionJson());
    await tester.pumpWidget(
      env.app(
        Scaffold(body: SingleChildScrollView(child: RequestForm(section: section, onCreated: (_) {}))),
        overrides: [requestsRepoProvider.overrideWithValue(_FakeRequestsRepo(ApiClient(env.store)))],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сантехник'));
    await tester.ensureVisible(find.byKey(const ValueKey('rf-submit')));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(const ValueKey('rf-description'))).bottom, lessThan(0));
    await tester.tap(find.byKey(const ValueKey('rf-submit')));
    await tester.pumpAndSettle();
    final field = tester.getRect(find.byKey(const ValueKey('rf-description')));
    expect(field.top, greaterThanOrEqualTo(0));
    expect(field.bottom, lessThan(640));
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('SectionScreen opens RequestForm for SERVICE section', (tester) async {
    useNarrowPhone(tester, height: 1400);
    final env = await TestEnv.create(lang: 'tg');
    final section = SectionDetail.fromJson(_sampleServiceSectionJson());

    await tester.pumpWidget(
      env.app(
        const SectionScreen(slug: 'uslugi'),
        overrides: [sectionProvider('uslugi').overrideWith((ref) async => section)],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(RequestForm), findsOneWidget);
    expect(find.text('Хизматрасонӣ ва устоҳо'), findsWidgets);
  });

  testWidgets('RequestScreen shows assigned master and call button at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 1600);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    final repo = _FakeRequestsRepo(ApiClient(env.store), detail: ServiceRequest.fromJson(_sampleRequestJson(status: 'ASSIGNED', withMaster: true)));

    await tester.pumpWidget(
      env.app(
        const RequestScreen(id: 'req1'),
        overrides: [
          requestsRepoProvider.overrideWithValue(repo),
          requestChangedStreamProvider.overrideWith((ref) => const Stream<RequestChangedEvent>.empty()),
          chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Дархости №507'), findsWidgets);
    expect(find.text('Баҳром'), findsOneWidget);
    expect(find.text('+992 91 555 44 33'), findsOneWidget);
    expect(find.byKey(const ValueKey('req-call-master')), findsOneWidget);
    expect(find.text('Оби кран дар ошхона мечакад'), findsOneWidget);
  });

  testWidgets('RequestScreen NEW state allows cancelling via confirm bottom sheet', (tester) async {
    useNarrowPhone(tester, height: 1600);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    final repo = _FakeRequestsRepo(
      ApiClient(env.store),
      detail: ServiceRequest.fromJson(_sampleRequestJson(status: 'NEW', withMaster: false, canCancel: true)),
    );

    await tester.pumpWidget(
      env.app(
        const RequestScreen(id: 'req1'),
        overrides: [
          requestsRepoProvider.overrideWithValue(repo),
          requestChangedStreamProvider.overrideWith((ref) => const Stream<RequestChangedEvent>.empty()),
          chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Дархостро гирифтем'), findsWidgets);
    await tester.ensureVisible(find.byKey(const ValueKey('req-cancel-btn')));
    await tester.tap(find.byKey(const ValueKey('req-cancel-btn')));
    await tester.pumpAndSettle();

    // Шторка подтверждения отмены.
    expect(find.text('Дархости №507-ро бекор кунем?'), findsOneWidget);
    await tester.tap(find.text('Ҳа, бекор кардан'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(repo.cancelCalls, 1);
    expect(find.text('Дархост бекор шуд'), findsWidgets);
  });

  testWidgets('RequestScreen DONE shows final amount', (tester) async {
    useNarrowPhone(tester, height: 1600);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    final repo = _FakeRequestsRepo(
      ApiClient(env.store),
      detail: ServiceRequest.fromJson(_sampleRequestJson(status: 'DONE', withMaster: true, finalAmount: 150)),
    );

    await tester.pumpWidget(
      env.app(
        const RequestScreen(id: 'req1'),
        overrides: [
          requestsRepoProvider.overrideWithValue(repo),
          requestChangedStreamProvider.overrideWith((ref) => const Stream<RequestChangedEvent>.empty()),
          chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text(money(150, 'tg')), findsOneWidget);
    expect(find.byKey(const ValueKey('req-call-master')), findsNothing);
  });

  testWidgets('RequestsScreen renders list rows at 360px in tg', (tester) async {
    useNarrowPhone(tester, height: 900);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    final item = RequestListItem.fromJson({
      'id': 'req1',
      'number': 507,
      'form': 'SERVICE',
      'status': 'ASSIGNED',
      'statusLabel': 'Усто таъин шуд',
      'section': {'slug': 'uslugi', 'name': 'Хизматрасонӣ', 'icon': 'wrench'},
      'category': 'Сантехник',
      'description': 'Оби кран мечакад',
      'masterName': 'Баҳром',
      'visitText': 'фардо соати 10:00',
      'createdAt': '2026-12-17T06:00:00Z',
    });
    final repo = _FakeRequestsRepo(ApiClient(env.store), items: [item]);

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
    expect(find.text('Дархости №507'), findsOneWidget);
    expect(find.text('Сантехник'), findsOneWidget);
    expect(find.text('Усто Баҳром, фардо соати 10:00'), findsOneWidget);
  });

  testWidgets('ChatBubble with meta.requestId renders open request button and strips trailing URL', (tester) async {
    useNarrowPhone(tester, height: 800);
    final env = await TestEnv.create(lang: 'ru');
    final msg = ChatMessage.fromJson({
      'id': 'mr1',
      'conversationId': 'cv1',
      'direction': 'OUT',
      'author': 'BOT',
      'text': 'На заявку №507 назначен мастер Баҳром. Подробнее: https://yordamchi.tj/ru/requests/req1',
      'attachments': [],
      'meta': {'kind': 'status', 'requestId': 'req1', 'status': 'ASSIGNED'},
      'createdAt': '2026-12-17T06:20:00Z',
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
    expect(find.text('На заявку №507 назначен мастер Баҳром.'), findsOneWidget);
    expect(find.textContaining('https://'), findsNothing);
    await tester.tap(find.text('Открыть заявку'));
    expect(opened, 'req1');
  });
}
