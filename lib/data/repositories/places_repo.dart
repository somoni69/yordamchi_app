import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/i18n/i18n.dart';
import '../models/json.dart';
import '../models/place.dart';

/// Справочник мест для «Помощи с адресом» (`GET /places`, `GET /places/meta`). Без входа.
class PlacesRepo {
  PlacesRepo(this._api);

  final ApiClient _api;

  /// GET /places/meta?lang= — сколько мест, категории с количеством, районы.
  Future<PlacesMeta> meta({String? lang}) async => PlacesMeta.fromJson(
    asMap(await _api.get('/places/meta', query: {'lang': lang ?? _api.lang})),
  );

  /// GET /places?q=&category=&district=&lang=&page= — только включённые места.
  Future<PlaceListPage> list({String? q, String? category, String? district, int page = 1, String? lang}) async =>
      PlaceListPage.fromJson(
        asMap(
          await _api.get(
            '/places',
            query: {
              'lang': lang ?? _api.lang,
              'page': page,
              if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
              if (category != null && category.isNotEmpty) 'category': category,
              if (district != null && district.isNotEmpty) 'district': district,
            },
          ),
        ),
      );
}

final placesRepoProvider = Provider<PlacesRepo>((ref) => PlacesRepo(ref.watch(apiClientProvider)));

/// Метаданные справочника мест (перезагружаются при смене языка).
final placesMetaProvider = FutureProvider<PlacesMeta>((ref) {
  final lang = ref.watch(localeProvider).code;
  return ref.watch(placesRepoProvider).meta(lang: lang);
});
