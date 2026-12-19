import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../models/json.dart';
import '../models/settings.dart';

class SettingsRepo {
  SettingsRepo(this._api);

  final ApiClient _api;

  /// GET /settings/public.
  Future<PublicSettings> publicSettings() async => PublicSettings.fromJson(asMap(await _api.get('/settings/public', anonymous: true)));
}

final settingsRepoProvider = Provider<SettingsRepo>((ref) => SettingsRepo(ref.watch(apiClientProvider)));

/// Публичные настройки магазина (кэшируются на время жизни приложения; `ref.invalidate` для обновления).
final publicSettingsProvider = FutureProvider<PublicSettings>((ref) => ref.watch(settingsRepoProvider).publicSettings());
