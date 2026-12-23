/// Форматирование — зеркало web `shared/lib/utils.ts`.
/// Язык передаётся как 'ru' | 'tg' (AppLang.code).
library;

/// Разделитель тысяч ru-RU (неразрывный пробел).
const String _group = ' ';

/// Смещение Душанбе (Asia/Dushanbe, UTC+5, без перехода на летнее время).
const Duration dushanbeOffset = Duration(hours: 5);

String _groupInt(String digits) {
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(_group);
    buf.write(digits[i]);
  }
  return buf.toString();
}

/// Число в формате ru-RU: группировка разрядов, запятая, [minFraction]..[maxFraction] знаков.
/// Как Intl: 4-значные числа тоже группируются («1 234»).
String formatNumber(num value, {int minFraction = 0, int maxFraction = 3}) {
  final negative = value < 0;
  final fixed = value.abs().toStringAsFixed(maxFraction);
  var intPart = fixed;
  var frac = '';
  final dot = fixed.indexOf('.');
  if (dot >= 0) {
    intPart = fixed.substring(0, dot);
    frac = fixed.substring(dot + 1);
  }
  while (frac.length > minFraction && frac.endsWith('0')) {
    frac = frac.substring(0, frac.length - 1);
  }
  final s = _groupInt(intPart) + (frac.isEmpty ? '' : ',$frac');
  return negative && double.parse(fixed) != 0 ? '-$s' : s;
}

/// 1234.5 → «1 234,50 сом.» / «1 234,50 сомонӣ». Целое — без копеек.
String money(num? value, [String lang = 'ru']) {
  final v = value ?? 0;
  final isInt = v == v.truncate();
  final s = formatNumber(v, minFraction: isInt ? 0 : 2, maxFraction: isInt ? 0 : 2);
  return '$s ${lang == 'tg' ? 'сомонӣ' : 'сом.'}';
}

/// Только число суммы без валюты (для крупного вывода с отдельной подписью).
String moneyNumber(num? value) {
  final v = value ?? 0;
  final isInt = v == v.truncate();
  return formatNumber(v, minFraction: isInt ? 0 : 2, maxFraction: isInt ? 0 : 2);
}

/// Количество: до 3 знаков, запятая («1,5»).
String num3(num value, [int digits = 3]) => formatNumber(value, maxFraction: digits);

const Map<String, List<String>> _units = {
  'PCS': ['шт', 'дона'],
  'KG': ['кг', 'кг'],
  'L': ['л', 'л'],
  'PACK': ['уп', 'қуттӣ'],
  'BAG': ['меш.', 'халта'],
  'M2': ['м²', 'м²'],
  'M3': ['м³', 'м³'],
  'TON': ['т', 'т'],
  'M': ['м', 'м'],
};

/// Подпись единицы: PCS → «шт» / «дона».
String unitLabel(String unit, [String lang = 'ru']) {
  final pair = _units[unit];
  if (pair == null) return unit;
  return pair[lang == 'tg' ? 1 : 0];
}

/// «1,5 кг», «2 шт».
String qty(num value, String unit, [String lang = 'ru']) => '${num3(value)} ${unitLabel(unit, lang)}';

/// Ввод телефона по маске «+992 XX XXX XX XX».
String phoneMask(String raw) {
  var d = raw.replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('992')) d = d.substring(3);
  if (d.length > 9) d = d.substring(0, 9);
  final parts = <String>[
    if (d.isNotEmpty) d.substring(0, d.length < 2 ? d.length : 2),
    if (d.length > 2) d.substring(2, d.length < 5 ? d.length : 5),
    if (d.length > 5) d.substring(5, d.length < 7 ? d.length : 7),
    if (d.length > 7) d.substring(7, d.length < 9 ? d.length : 9),
  ];
  return '+992 ${parts.join(' ')}'.trimRight();
}

/// Номер полный: 12 цифр с кодом 992.
bool phoneValid(String masked) => masked.replaceAll(RegExp(r'\D'), '').length == 12;

/// Только цифры номера (для отправки можно и маску — сервер принимает любой формат).
String phoneDigits(String masked) => masked.replaceAll(RegExp(r'\D'), '');

const List<String> _monthsGenitive = [
  'января',
  'февраля',
  'марта',
  'апреля',
  'мая',
  'июня',
  'июля',
  'августа',
  'сентября',
  'октября',
  'ноября',
  'декабря',
];

const List<String> _monthsTajik = [
  'январ',
  'феврал',
  'март',
  'апрел',
  'май',
  'июн',
  'июл',
  'август',
  'сентябр',
  'октябр',
  'ноябр',
  'декабр',
];

String _monthName(int month, String lang) => (lang == 'tg' ? _monthsTajik : _monthsGenitive)[month - 1];

/// Время в Душанбе (UTC+5). Принимает DateTime или ISO-строку.
DateTime? toDushanbe(Object? date) {
  DateTime? d;
  if (date is DateTime) {
    d = date;
  } else if (date is String && date.isNotEmpty) {
    d = DateTime.tryParse(date);
  }
  if (d == null) return null;
  return d.toUtc().add(dushanbeOffset);
}

String _two(int v) => v.toString().padLeft(2, '0');

/// «5 декабря, 14:30» / «5 декабр, 14:30» (Asia/Dushanbe). null → ''.
String dateTime(Object? date, [String lang = 'ru']) {
  final d = toDushanbe(date);
  if (d == null) return '';
  return '${d.day} ${_monthName(d.month, lang)}, ${_two(d.hour)}:${_two(d.minute)}';
}

/// Сегодня — только время, раньше — с датой: «14:05» / «22 декабря, 11:25» (Asia/Dushanbe).
String shortWhen(Object? date, [String lang = 'ru']) =>
    dateOnly(date, lang) == dateOnly(DateTime.now(), lang) ? timeOnly(date) : dateTime(date, lang);

/// «5 декабря» / «5 декабр» (Asia/Dushanbe).
String dateOnly(Object? date, [String lang = 'ru']) {
  final d = toDushanbe(date);
  if (d == null) return '';
  return '${d.day} ${_monthName(d.month, lang)}';
}

/// Часы работы: соседние дни с одинаковым временем — одной строкой («Пн–Сб 08:00–22:00» или «Ежедневно 08:00–22:00»).
/// [days] — записи `{day: 0..6 (0=Вс), enabled, open, close}`.
List<String> formatWorkHours(
  List<({int day, bool enabled, String open, String close})> days, {
  required String dailyLabel,
  required List<String> dayNames,
}) {
  if (days.isEmpty || dayNames.length < 7) return const [];
  final byDay = {for (final d in days) d.day: d};
  final order = [1, 2, 3, 4, 5, 6, 0].map((d) => byDay[d]).whereType<({int day, bool enabled, String open, String close})>().toList();
  final groups = <({int from, int to, String time})>[];
  for (var i = 0; i < order.length; i++) {
    final d = order[i];
    if (!d.enabled) continue;
    final time = '${d.open}–${d.close}';
    if (groups.isNotEmpty && groups.last.time == time && groups.last.to == i - 1) {
      final last = groups.removeLast();
      groups.add((from: last.from, to: i, time: last.time));
    } else {
      groups.add((from: i, to: i, time: time));
    }
  }
  if (groups.length == 1 && groups.first.from == 0 && groups.first.to == 6) {
    return ['$dailyLabel ${groups.first.time}'];
  }
  return [
    for (final g in groups) '${dayNames[g.from]}${g.to > g.from ? '–${dayNames[g.to]}' : ''} ${g.time}',
  ];
}

/// «14:30» (Asia/Dushanbe).
String timeOnly(Object? date) {
  final d = toDushanbe(date);
  if (d == null) return '';
  return '${_two(d.hour)}:${_two(d.minute)}';
}
