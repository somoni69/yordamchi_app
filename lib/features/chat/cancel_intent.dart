/// Клиент просит отменить заказ словами: «отмените», «отмена», «не надо», «бекор кунед».
/// По ответу только показываем кнопку «Отменить заказ №…» — сами ничего не отменяем.
/// Сайту это подсказывает сервер, приложению — нет, поэтому здесь копия правила:
/// `apps/api/src/modules/orders/cancel-intent.ts` (и его примеры в тестах).
library;

/// «отмените», «отмена», «otmena»; но не «отменный» (отличный) и не «отменили», «отменён» (уже случилось).
final _cancel = RegExp(r'^((отмен|атмен)(?!н|ил|ен)|otmen(?!il)|аннулир)');
final _cancelTg = RegExp(r'^(бекор|bekor)$');

/// «бекор накунед» — не отменять; «бекор кардед», «бекор шуд» — уже случилось.
final _keepTg = RegExp(r'^((накун|накард|нашав|нагард|nakun|nakard|nashav)|(кардед|кардам|кард|карданд|шуд|шудааст|шудаст)$)');

/// Просьба с условием, вопрос о причине: ответит оператор.
final _asks = RegExp(r'^(почему|зачем|кто|если|чаро|агар)$');

/// «отменять … не надо», «отмена не нужна».
final _notRequest = RegExp(
  r'(^| )((отмен|атмен)[а-я]*ть|бекор кардан)( [^ ]+){0,3} (не (надо|нада|нужно|буду|будем|хочу|хотим|стоит)|(даркор|лозим|зарур) нест|намехоҳам|намехохам)( |$)|(^| )отмена не нужна( |$)',
);
final _order = RegExp(r'^(заказ(а|ы|у|ом|ик)?|zakaz(a|i|y)?|фармоиш(ро|и|ам|амро|атон|ҳоро|хоро)?|farmoish\w*)$');

/// Слова, которые ничего не добавляют к просьбе: вежливость, «я», «уже».
final _filler = ('а и но да ну ой так вот то же же-то пожалуйста пожалуста пож пж плиз спасибо извините простите прошу просьба здравствуйте здрасте салом салам ассалому ассалом алейкум алайкум добрый день вечер утро '
        'я мне мы нам мой моя мое мои наш наше его ее их это этот эту вам вас вы '
        'хочу хотел хотела хотим хотели бы можно можете могли нужно надо давайте все всё весь вообще совсем полностью уже номер оператор передумал передумала передумали решил решила '
        'лутфан илтимос ман мо маро барои ин он хамаашро ҳамаашро ҳамааш хамааш акнун рахмат ташаккур мебахшед мумкин мехоҳам мехохам метавонед аз худам шумо '
        'кунед кун кунам кунем кардан мекунам мекунем карда мешавад шавад кардам kuned kun kunam kardan pozhaluysta pojaluysta')
    .split(' ')
    .toSet();

/// «Больше не надо» — ответ на «что-нибудь ещё?», а не отмена.
final _soft = 'больше ничего пока сейчас срочно потом дигар ҳоло холо'.split(' ').toSet();
final _later = RegExp(r'(^| )(срочно|пока|сейчас|ҳоло|холо)( |$)');
final _notNeeded = RegExp(r'(^| )(не|ни) (надо|нада|нужно|нужен|нужна|нужны|хочу|хотим|буду|будем|требуется)( |$)');
final _notNeededTg = RegExp(r'(^| )((даркор|лозим|зарур) нест|намехоҳам|намехохам)( |$)');

String _normalize(String text) => text
    .toLowerCase()
    .replaceAll('ё', 'е')
    .replaceAll(RegExp(r'[^\p{L}\p{N}\s-]', unicode: true), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

bool wantsCancel(String? raw) {
  final text = _normalize(raw ?? '');
  if (text.isEmpty || text.length > 300) return false;
  final words = text.split(' ');
  bool isCancel(String w) => _cancel.hasMatch(w) || _cancelTg.hasMatch(w);
  bool plain(String w) => isCancel(w) || _order.hasMatch(w) || _filler.contains(w) || _soft.contains(w) || RegExp(r'^\d+$').hasMatch(w);
  if (words.any(_asks.hasMatch) || _notRequest.hasMatch(text)) return false;

  // «не надо» само по себе — уже просьба; остальные слова проверяем без него
  final rest = text.replaceFirst(_notNeeded, ' ').replaceFirst(_notNeededTg, ' ').split(' ').where((w) => w.isNotEmpty).toList();

  final at = words.indexWhere(isCancel);
  if (at >= 0) {
    // «не отменяйте», «бекор накунед»; «не нужно пока отменять» — но «больше не надо, отмените» — просьба
    final infinitive = words[at].endsWith('ть');
    final before = words.sublist((at - (infinitive ? 3 : 1)).clamp(0, at), at);
    if (before.contains('не') || (at + 1 < words.length && _keepTg.hasMatch(words[at + 1]))) return false;
    if (rest.every(plain)) return true;
    // «отмените заказ, я уехал»: заказ назван целиком. «Отмените в заказе лук» — нет
    for (var i = 0; i < words.length; i++) {
      if (_order.hasMatch(words[i]) && (i - at).abs() <= 3 && !(i > 0 && const {'из', 'в', 'к', 'аз', 'ба'}.contains(words[i - 1]))) return true;
    }
    return false;
  }

  if (!_notNeeded.hasMatch(text) && !_notNeededTg.hasMatch(text)) return false;
  // «не надо» — отмена, только если больше ни о чём не сказано: «лук не надо», «не надо звонить» — о другом
  if (!rest.every(plain)) return false;
  return rest.any(_order.hasMatch) ? !_later.hasMatch(text) : !rest.any(_soft.contains);
}
