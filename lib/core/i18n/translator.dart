/// Чистый переводчик без Flutter-зависимостей (тестируется юнит-тестами).
///
/// Ключи «a.b.c», подстановки `{var}`, множественное число — объект `{one, few, many}`,
/// выбирается по `vars['count']` (русские правила; таджикский всегда `one`).
/// Нет ключа в tg → берётся ru; нет нигде → возвращается сам ключ.
class Translator {
  Translator({required this.lang, required this.primary, this.fallback});

  /// 'ru' | 'tg'
  final String lang;

  /// Словарь текущего языка.
  final Map<String, dynamic> primary;

  /// Запасной словарь (ru для tg).
  final Map<String, dynamic>? fallback;

  static final RegExp _var = RegExp(r'\{(\w+)\}');

  String call(String key, [Map<String, Object?>? vars]) => t(key, vars);

  String t(String key, [Map<String, Object?>? vars]) {
    final fb = fallback;
    Object? v = lookup(primary, key);
    if (v == null && fb != null) v = lookup(fb, key);
    final count = vars?['count'];
    if (v is Map && v.containsKey('one') && count is num) {
      final cat = lang == 'ru' ? pluralRu(count) : 'one';
      v = v[cat] ?? v['many'] ?? v['one'];
    }
    if (v is! String) return key;
    if (vars == null || vars.isEmpty) return v;
    return v.replaceAllMapped(_var, (m) {
      final name = m.group(1)!;
      final value = vars[name];
      return value != null ? _str(value) : m.group(0)!;
    });
  }

  /// Есть ли ключ (в основном или запасном словаре).
  bool has(String key) {
    final fb = fallback;
    return lookup(primary, key) != null || (fb != null && lookup(fb, key) != null);
  }

  static String _str(Object value) {
    if (value is double && value == value.truncateToDouble()) return value.toInt().toString();
    return value.toString();
  }

  static Object? lookup(Map<String, dynamic> dict, String key) {
    Object? node = dict;
    for (final part in key.split('.')) {
      if (node is Map && node.containsKey(part)) {
        node = node[part];
      } else {
        return null;
      }
    }
    return node;
  }

  /// Категория множественного числа для русского (CLDR): one | few | many | other.
  static String pluralRu(num n) {
    if (n != n.truncate()) return 'other';
    final i = n.abs().toInt();
    final m10 = i % 10;
    final m100 = i % 100;
    if (m10 == 1 && m100 != 11) return 'one';
    if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return 'few';
    return 'many';
  }

  /// Глубокое слияние: значения [over] поверх [base] (для app_*.json поверх веб-словарей).
  static Map<String, dynamic> merge(Map<String, dynamic> base, Map<String, dynamic> over) {
    final out = Map<String, dynamic>.from(base);
    over.forEach((k, v) {
      final b = out[k];
      if (b is Map<String, dynamic> && v is Map<String, dynamic> && !v.containsKey('one')) {
        out[k] = merge(b, v);
      } else {
        out[k] = v;
      }
    });
    return out;
  }
}
