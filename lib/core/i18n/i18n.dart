import 'dart:convert';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage.dart';
import 'translator.dart';

export 'translator.dart';

enum AppLang {
  ru('ru'),
  tg('tg');

  const AppLang(this.code);

  /// 'ru' | 'tg' — значение `lang` в API.
  final String code;

  Locale get locale => Locale(code);

  /// Подпись переключателя: RU / TJ.
  String get short => this == ru ? 'RU' : 'TJ';

  /// Название языка для настроек.
  String get nativeName => this == ru ? 'Русский' : 'Тоҷикӣ';

  static AppLang fromCode(String? code) => code == 'tg' ? AppLang.tg : AppLang.ru;
}

/// Загруженные словари: веб (ru/tg.json) + app-оверлей (app_ru/app_tg.json).
class Dictionaries {
  const Dictionaries({required this.ru, required this.tg});

  final Map<String, dynamic> ru;
  final Map<String, dynamic> tg;

  static Future<Dictionaries> load([AssetBundle? bundle]) async {
    final b = bundle ?? rootBundle;
    Future<Map<String, dynamic>> read(String name) async {
      try {
        final raw = await b.loadString('assets/i18n/$name.json');
        final decoded = jsonDecode(raw);
        return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
      } catch (_) {
        return <String, dynamic>{};
      }
    }

    // Оверлеи по группам фич: app_* (общие), app_flow_* (список/подборка/заказы),
    // app_shop_* (каталог/корзина), app_account_* (вход/профиль/чат).
    const overlays = ['app', 'app_flow', 'app_shop', 'app_account'];
    final ru = await read('ru');
    final tg = await read('tg');
    var mergedRu = ru;
    var mergedTg = tg;
    for (final o in overlays) {
      mergedRu = Translator.merge(mergedRu, await read('${o}_ru'));
      mergedTg = Translator.merge(mergedTg, await read('${o}_tg'));
    }
    return Dictionaries(ru: mergedRu, tg: mergedTg);
  }

  Translator translator(AppLang lang) =>
      lang == AppLang.tg ? Translator(lang: 'tg', primary: tg, fallback: ru) : Translator(lang: 'ru', primary: ru);
}

/// Словари, загружаются в main() и подменяются через overrides.
final dictionariesProvider = Provider<Dictionaries>((ref) => throw UnimplementedError('dictionariesProvider must be overridden in main()'));

/// Язык интерфейса, хранится в SharedPreferences (по умолчанию ru).
final localeProvider = NotifierProvider<LocaleNotifier, AppLang>(LocaleNotifier.new);

class LocaleNotifier extends Notifier<AppLang> {
  static const _key = 'ydm.locale';

  @override
  AppLang build() => AppLang.fromCode(ref.watch(sharedPreferencesProvider).getString(_key));

  Future<void> set(AppLang lang) async {
    if (lang == state) return;
    state = lang;
    await ref.read(sharedPreferencesProvider).setString(_key, lang.code);
  }
}

/// Переводчик для текущего языка.
final translatorProvider = Provider<Translator>((ref) {
  return ref.watch(dictionariesProvider).translator(ref.watch(localeProvider));
});

/// Делает Translator доступным через `context.t(...)`. Ставится в MaterialApp.builder.
class TranslatorScope extends InheritedWidget {
  const TranslatorScope({super.key, required this.translator, required this.lang, required super.child});

  final Translator translator;
  final AppLang lang;

  static TranslatorScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<TranslatorScope>();

  @override
  bool updateShouldNotify(TranslatorScope oldWidget) => oldWidget.translator != translator || oldWidget.lang != lang;
}

final Translator _emptyTranslator = Translator(lang: 'ru', primary: const {});

extension TranslateContext on BuildContext {
  /// Перевод: `context.t('order.title', {'n': 12})`.
  String t(String key, [Map<String, Object?>? vars]) => (TranslatorScope.maybeOf(this)?.translator ?? _emptyTranslator).t(key, vars);

  Translator get translator => TranslatorScope.maybeOf(this)?.translator ?? _emptyTranslator;

  /// Текущий язык интерфейса.
  AppLang get lang => TranslatorScope.maybeOf(this)?.lang ?? AppLang.ru;
}

extension TranslateRef on WidgetRef {
  /// Перевод вне build (в колбэках): `ref.t('checkout.done')`.
  String t(String key, [Map<String, Object?>? vars]) => read(translatorProvider).t(key, vars);

  AppLang get lang => read(localeProvider);
}
