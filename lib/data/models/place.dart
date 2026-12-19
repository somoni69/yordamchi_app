import 'json.dart';
import 'service_request.dart';

/// Место справочника (`GET /places`).
class Place {
  const Place({
    required this.id,
    required this.name,
    required this.category,
    required this.categoryLabel,
    this.district,
    required this.address,
    this.landmark,
    this.phone,
    this.hours,
    this.lat,
    this.lng,
    this.mapUrl,
    this.links,
  });

  final String id;
  final String name;
  final String category;
  final String categoryLabel;
  final String? district;
  final String address;
  final String? landmark;
  final String? phone;
  final String? hours;
  final double? lat;
  final double? lng;
  final String? mapUrl;
  final MapLinksData? links;

  factory Place.fromJson(Json j) => Place(
    id: asString(j['id']),
    name: asString(j['name']),
    category: asString(j['category']),
    categoryLabel: asString(j['categoryLabel']),
    district: asStringOrNull(j['district']),
    address: asString(j['address']),
    landmark: asStringOrNull(j['landmark']),
    phone: asStringOrNull(j['phone']),
    hours: asStringOrNull(j['hours']),
    lat: asDoubleOrNull(j['lat']),
    lng: asDoubleOrNull(j['lng']),
    mapUrl: asStringOrNull(j['mapUrl']),
    links: MapLinksData.fromJsonOrNull(j['links']),
  );
}

class PlaceListPage {
  const PlaceListPage({required this.items, required this.total, required this.page, required this.pages});

  final List<Place> items;
  final int total;
  final int page;
  final int pages;

  bool get hasMore => page < pages;

  factory PlaceListPage.fromJson(Json j) => PlaceListPage(
    items: asList(j['items'], Place.fromJson),
    total: asInt(j['total']),
    page: asInt(j['page'], 1),
    pages: asInt(j['pages'], 1),
  );
}

class PlaceCategoryCount {
  const PlaceCategoryCount({required this.id, required this.name, required this.count});

  final String id;
  final String name;
  final int count;

  factory PlaceCategoryCount.fromJson(Json j) => PlaceCategoryCount(
    id: asString(j['id']),
    name: asString(j['name']),
    count: asInt(j['count']),
  );
}

/// Метаданные справочника мест (`GET /places/meta`).
class PlacesMeta {
  const PlacesMeta({this.total = 0, this.categories = const [], this.districts = const []});

  final int total;
  final List<PlaceCategoryCount> categories;
  final List<String> districts;

  bool get isEmpty => total <= 0;

  factory PlacesMeta.fromJson(Json j) => PlacesMeta(
    total: asInt(j['total']),
    categories: asList(j['categories'], PlaceCategoryCount.fromJson),
    districts: asStringList(j['districts']),
  );
}
