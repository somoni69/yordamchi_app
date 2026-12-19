/// Null-safe помощники разбора JSON.
typedef Json = Map<String, dynamic>;

double asDouble(Object? v, [double fallback = 0]) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? fallback;
  return fallback;
}

double? asDoubleOrNull(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

int asInt(Object? v, [int fallback = 0]) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? fallback;
  return fallback;
}

int? asIntOrNull(Object? v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v);
  return null;
}

String asString(Object? v, [String fallback = '']) {
  if (v == null) return fallback;
  if (v is String) return v;
  return v.toString();
}

String? asStringOrNull(Object? v) {
  if (v == null) return null;
  if (v is String) return v;
  return v.toString();
}

bool asBool(Object? v, [bool fallback = false]) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) return v == 'true' || v == '1';
  return fallback;
}

DateTime? asDate(Object? v) {
  if (v is String && v.isNotEmpty) return DateTime.tryParse(v);
  return null;
}

Json asMap(Object? v) => v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};

Json? asMapOrNull(Object? v) => v is Map ? v.cast<String, dynamic>() : null;

List<T> asList<T>(Object? v, T Function(Json json) parse) {
  if (v is! List) return <T>[];
  return v.whereType<Map>().map((e) => parse(e.cast<String, dynamic>())).toList();
}

List<String> asStringList(Object? v) {
  if (v is! List) return const <String>[];
  return v.where((e) => e != null).map((e) => e.toString()).toList();
}
