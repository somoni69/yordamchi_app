import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/api/session.dart';
import 'package:yordamchi/core/i18n/fallback_localizations.dart';
import 'package:yordamchi/core/i18n/i18n.dart';
import 'package:yordamchi/core/storage.dart';
import 'package:yordamchi/core/theme/app_theme.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/home/home_screen.dart';

/// Профиль без сети: me() отдаёт закэшированный профиль.
class FakeProfileRepo extends ProfileRepo {
  FakeProfileRepo(this.store) : super(ApiClient(store));

  final SessionStore store;

  @override
  Future<CustomerProfile?> me() async => store.profile;
}

/// Чат без сети.
class FakeChatRepo extends ChatRepo {
  FakeChatRepo(SessionStore store, this.state) : super(ApiClient(store));

  ChatState state;

  @override
  Future<ChatState> get() async => state;
}

const sampleCustomer = {
  'id': 'c1',
  'name': 'Фарход',
  'phone': '992901234567',
  'phoneFormatted': '+992 90 123 45 67',
  'isGuest': false,
  'lang': 'ru',
  'notifyStatus': true,
  'notifyPromos': false,
  'addresses': [
    {'id': 'a1', 'text': 'Рудаки 10, кв 5', 'isDefault': true},
  ],
};

final samplePublicSettings = PublicSettings.fromJson({
  'deliveryFee': 10,
  'work': {'isOpen': true},
  'workHours': [for (var d = 0; d < 7; d++) {'day': d, 'enabled': true, 'open': '08:00', 'close': '22:00'}],
  'store': {'name': 'Ёрдамчи', 'phone': '+992 90 000 00 00', 'telegram': '@yordamchi', 'whatsapp': '992900000000'},
});

class TestEnv {
  TestEnv(this.prefs, this.store, this.dicts);

  final SharedPreferences prefs;
  final SessionStore store;
  final Dictionaries dicts;

  /// Словари грузятся один раз: повторный rootBundle.loadString больших файлов в fake-async зависает.
  static Dictionaries? _dicts;

  static Future<TestEnv> create({CustomerProfile? profile, bool session = false, String lang = 'ru', bool voiceHintSeen = true}) async {
    SharedPreferences.setMockInitialValues({
      'ydm.locale': lang,
      if (voiceHintSeen) 'ydm.voiceHintSeen': true,
      if (profile != null) 'ydm.c.profile': jsonEncode(profile.toJson()),
    });
    FlutterSecureStorage.setMockInitialValues({
      if (session) 'ydm.c.access': 'access',
      if (session) 'ydm.c.refresh': 'refresh',
    });
    final prefs = await SharedPreferences.getInstance();
    final store = SessionStore(prefs);
    await store.load();
    final dicts = _dicts ??= await Dictionaries.load();
    return TestEnv(prefs, store, dicts);
  }

  /// Главная с маршрутами: после отправки списка приложение переходит на вкладку чата.
  Widget homeApp({List<Override> overrides = const [], ProfileRepo? profileRepo, List<AppSection> sections = const []}) => app(
    const SizedBox.shrink(),
    profileRepo: profileRepo,
    router: GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
        GoRoute(path: '/messages', builder: (_, _) => const Scaffold(body: Text('chat-tab'))),
        GoRoute(path: '/orders/:id', builder: (_, s) => Scaffold(body: Text('order-${s.pathParameters['id']}'))),
      ],
    ),
    overrides: [
      sectionsProvider.overrideWith((ref) async => sections),
      bannersProvider.overrideWith((ref) async => const []),
      promotionsProvider.overrideWith((ref) async => const []),
      newProductsProvider.overrideWith((ref) async => const []),
      popularProductsProvider.overrideWith((ref) async => const []),
      categoriesProvider.overrideWith((ref) async => const []),
      ...overrides,
    ],
  );

  Widget app(Widget home, {List<Override> overrides = const [], ProfileRepo? profileRepo, GoRouter? router, bool realSettings = false}) {
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        sessionStoreProvider.overrideWithValue(store),
        dictionariesProvider.overrideWithValue(dicts),
        profileRepoProvider.overrideWithValue(profileRepo ?? FakeProfileRepo(store)),
        if (!realSettings) publicSettingsProvider.overrideWith((ref) async => samplePublicSettings),
        ...overrides,
      ],
      child: Consumer(
        builder: (context, ref, _) {
          final lang = ref.watch(localeProvider);
          final translator = ref.watch(translatorProvider);
          if (router != null) {
            return MaterialApp.router(
              theme: AppTheme.light(),
              locale: lang.locale,
              supportedLocales: appSupportedLocales,
              localizationsDelegates: appLocalizationsDelegates,
              builder: (context, child) => TranslatorScope(translator: translator, lang: lang, child: child!),
              routerConfig: router,
            );
          }
          return MaterialApp(
            theme: AppTheme.light(),
            locale: lang.locale,
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            builder: (context, child) => TranslatorScope(translator: translator, lang: lang, child: child!),
            home: home,
          );
        },
      ),
    );
  }
}

/// Телефон 360×2000 (узкий экран, вся лента помещается).
void useNarrowPhone(WidgetTester tester, {double height = 2000}) {
  tester.view.physicalSize = Size(360 * 2, height * 2);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}
