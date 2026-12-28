/// Сколько товаров в списке — для «Отправить · 9 товаров». Копия правила сайта: `apps/web/src/features/submit-list/item-count.ts`.
library;

/// Число и единица («2», «1,5», «3 кг», «10шт») товаром не считаются.
final _amount = RegExp(
  r'(^|\s)\d+(?:[.,]\d+)?\s*(?:кг|г|гр|л|мл|шт|уп|пач[а-я]*|дона|кило[а-я]*|литр[а-я]*)?(?=\s|$)',
  caseSensitive: false,
  unicode: true,
);
final _letter = RegExp(r'\p{L}', unicode: true);

List<String> _parts(String text) => [
  for (final s in text.split(RegExp(r'\n|;|,(?!\d)')))
    if (_letter.hasMatch(s)) s.trim(),
];

/// Строка — товар, запятая внутри строки тоже делит («молоко 2, хлеб»), но не «1,5 кг».
int countLines(String text) => _parts(text).length;

/// «чай зелёный» — один товар, «хлеб сахар» — два: по одному тексту не понять, решает каталог (`POST /lists/count`).
bool countUnsure(String text) => _parts(text).any((s) => s.replaceAll(_amount, ' ').trim().split(RegExp(r'\s+')).length > 1);
