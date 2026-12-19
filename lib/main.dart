import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/api/session.dart';
import 'core/i18n/i18n.dart';
import 'core/push/push_service.dart';
import 'core/storage.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/profile_repo.dart';
import 'shared/widgets/icon3d.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(appOverlayStyle);
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  // 3D-иконки — в фоне, параллельно с остальной инициализацией.
  unawaited(Icon3D.precacheAll().then((_) {}, onError: (Object _) {}));

  final prefs = await SharedPreferences.getInstance();
  final store = SessionStore(prefs);
  await store.load();
  final dictionaries = await Dictionaries.load();

  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      sessionStoreProvider.overrideWithValue(store),
      dictionariesProvider.overrideWithValue(dictionaries),
    ],
  );

  // Push: no-op, если Firebase не настроен. Никогда не бросает.
  await container.read(pushServiceProvider).init();

  // Освежить профиль в фоне (истёкший access обновится через refresh).
  if (store.hasSession) {
    unawaited(container.read(profileRepoProvider).me().then((_) {}, onError: (Object _) {}));
  }

  runApp(UncontrolledProviderScope(container: container, child: const YordamchiApp()));
}
