import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage.dart';

/// Ключ черновика списка покупок в SharedPreferences.
const String kListDraftKey = 'ydm.listDraft';

/// Список открыт из прошлого заказа («Повторить»): `{id, number}`.
const String kListRepeatKey = 'ydm.listRepeat';

/// Дописать строку в конец черновика, если такой там ещё нет (без учёта регистра).
String appendDraftLine(String current, String line) {
  final add = line.trim();
  if (add.isEmpty) return current;
  final lines = current.split('\n').map((l) => l.trim().toLowerCase()).toSet();
  if (lines.contains(add.toLowerCase())) return current;
  final base = current.trimRight();
  return base.isEmpty ? add : '$base\n$add';
}

/// Прошлый заказ, товары которого лежат в списке: его строки дают на сервере те же самые товары.
class RepeatOf {
  const RepeatOf({required this.id, required this.number});

  final String id;
  final int number;
}

class ListDraft {
  const ListDraft({this.text = '', this.repeatOf});

  final String text;
  final RepeatOf? repeatOf;
}

/// Черновик «Списка покупок» — один на всё приложение. Не пропадает при закрытии шторки, смене вкладки и перезапуске;
/// «Повторить» с любого экрана кладёт товары сюда.
class ListDraftNotifier extends Notifier<ListDraft> {
  @override
  ListDraft build() {
    final prefs = ref.read(sharedPreferencesProvider);
    final text = prefs.getString(kListDraftKey) ?? '';
    if (text.trim().isEmpty) return const ListDraft();
    RepeatOf? repeatOf;
    try {
      final raw = jsonDecode(prefs.getString(kListRepeatKey) ?? 'null');
      if (raw is Map && raw['id'] is String && raw['number'] is int) {
        repeatOf = RepeatOf(id: raw['id'] as String, number: raw['number'] as int);
      }
    } on FormatException catch (_) {
      // испорченная запись: строки всё равно подберутся по названию
    }
    return ListDraft(text: text, repeatOf: repeatOf);
  }

  /// Пустой список с прошлым заказом больше не связан.
  void setText(String text) => _save(ListDraft(text: text, repeatOf: text.trim().isEmpty ? null : state.repeatOf));

  /// Товары прошлого заказа дописываются к начатому списку — он не пропадает.
  void addRepeat(RepeatOf order, String lines) =>
      _save(ListDraft(text: lines.split('\n').fold(state.text, appendDraftLine), repeatOf: order));

  void clear() => _save(const ListDraft());

  void _save(ListDraft next) {
    state = next;
    final prefs = ref.read(sharedPreferencesProvider);
    unawaited(next.text.trim().isEmpty ? prefs.remove(kListDraftKey) : prefs.setString(kListDraftKey, next.text));
    final r = next.repeatOf;
    unawaited(r == null ? prefs.remove(kListRepeatKey) : prefs.setString(kListRepeatKey, jsonEncode({'id': r.id, 'number': r.number})));
  }
}

final listDraftProvider = NotifierProvider<ListDraftNotifier, ListDraft>(ListDraftNotifier.new);
