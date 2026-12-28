/// Заказ ждёт подтверждения, а клиент вместо кнопки пишет «да», «ок», «ҳа», «майлаш».
/// По ответу только показываем кнопку «Подтвердить заказ №…» — сами заказ не подтверждаем.
/// Сайту это подсказывает сервер, приложению — нет, поэтому здесь копия правила:
/// `apps/api/src/modules/orders/agree-intent.ts` (и его примеры в тестах).
library;

final _agree = ('да ага угу ок окей оке окэй хорошо хорош ладно верно правильно подтверждаю подтверждаем подтвердите подтвердить подтверждено согласен согласна согласны одобряю годится подходит устраивает '
        'ok okay okey da horosho xorosho '
        'ҳа ха ҳо хуб хубаш хубай майлаш майлашаш майли рози розӣ розиам розием бале оре ҳоп хоп тасдиқ тасдик дуруст '
        'ha hub khub xub maylash mayli rozi hop xop bale')
    .split(' ')
    .toSet();

/// Слова, которые ничего не добавляют к согласию.
final _filler = ('все всё весь это так ну а я мы конечно точно вполне очень спасибо пожалуйста пожалуста пож заказ заказа мой наш давайте давай можно меня нас '
        'аст ҳаст хаст ҳастам хастам ҳастем хастем мекунам мекунем кардам кунед мешавад бошад ҳамааш хамааш ҳамаашро хамаашро ҳама хама ман мо ин албатта рахмат ташаккур лутфан фармоиш фармоишро фармоиши '
        'spasibo rahmat rakhmat')
    .split(' ')
    .toSet();

/// Согласие и больше ничего: «да, но без хлеба», «ок, а когда?», «да, 2 кг» — уже не оно. Номер самого заказа не мешает.
bool saysYes(String? raw, [List<int> orderNumbers = const []]) {
  final text = raw ?? '';
  if (text.length > 120 || text.contains('?')) return false;
  final words = text
      .toLowerCase()
      .replaceAll(RegExp('[👍👌✅]', unicode: true), ' ок ')
      .replaceAll('ё', 'е')
      .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty && !orderNumbers.contains(int.tryParse(w)));
  return words.any(_agree.contains) && words.every((w) => _agree.contains(w) || _filler.contains(w));
}
