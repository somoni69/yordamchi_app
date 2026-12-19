import 'package:material_ui/material_ui.dart';

/// Таджикского нет во Flutter-локализациях (Material/Cupertino/Widgets).
/// Оборачиваем стандартные делегаты: для `tg` (и любых неподдержанных) грузим русские.
class _FallbackDelegate extends LocalizationsDelegate<dynamic> {
  const _FallbackDelegate(this.inner);

  final LocalizationsDelegate<dynamic> inner;

  static const Locale _ru = Locale('ru');

  Locale _resolve(Locale locale) => inner.isSupported(locale) ? locale : _ru;

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<dynamic> load(Locale locale) => inner.load(_resolve(locale));

  @override
  bool shouldReload(covariant LocalizationsDelegate<dynamic> old) => false;

  @override
  Type get type => inner.type;
}

/// Делегаты для MaterialApp: Material + Cupertino + Widgets с откатом tg → ru.
final List<LocalizationsDelegate<dynamic>> appLocalizationsDelegates = GlobalMaterialLocalizations.delegates
    .map<LocalizationsDelegate<dynamic>>((d) => _FallbackDelegate(d))
    .toList(growable: false);

const List<Locale> appSupportedLocales = [Locale('ru'), Locale('tg')];
