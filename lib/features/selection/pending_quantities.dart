import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../data/models/order.dart';
import 'selection_screen.dart' show mergeSelection;

/// Сколько ждём следующего нажатия, прежде чем сохранить.
const Duration kQuantitySaveDelay = Duration(milliseconds: 400);

/// Количество в «Проверьте заказ» и в карточке заказа в чате. Число на экране меняется сразу; на сервер уходит
/// последнее, через [kQuantitySaveDelay] после нажатия. Пока оно не сохранено, на экране то, что выбрал клиент:
/// ответ на старый запрос его не перебивает.
class PendingQuantities {
  PendingQuantities({required this.send, required this.savedOf, required this.onChanged, required this.onFailed, required this.onRolledBack}) {
    // приложение сворачивают раньше, чем прошла пауза, — последнее нажатие не теряем
    _lifecycle = AppLifecycleListener(onHide: _flush);
  }

  /// Сохранить количество позиции на сервере.
  final Future<void> Function(String itemId, double quantity) send;

  /// Количество, которое сейчас на сервере.
  final double? Function(String itemId) savedOf;
  final VoidCallback onChanged;

  /// Не сохранилось после паузы (об ошибке из [save] говорит тот, кто его вызвал).
  final ValueChanged<Object> onFailed;

  /// Не сохранилось: на экране снова прежнее число, вид стоит сверить с сервером.
  final VoidCallback onRolledBack;

  late final AppLifecycleListener _lifecycle;
  final Map<String, double> _wanted = {};
  Future<void> _queue = Future.value();
  Timer? _timer;
  bool _disposed = false;

  bool get isEmpty => _wanted.isEmpty;

  /// Заказ с количеством, которое выбрал клиент: сумма строки и итог считаются тут же, как на сервере.
  OrderView applyTo(OrderView s) => withQuantities(s, _wanted);

  void set(String itemId, double quantity) {
    _wanted[itemId] = quantity;
    onChanged();
    _timer?.cancel();
    _timer = Timer(kQuantitySaveDelay, _flush);
  }

  /// Сохранить всё, что на экране, сейчас; запросы идут по одному. Сорвалось то, что уже сохранялось, — тоже ошибка:
  /// «Подтвердить» нажали, пока на экране было несохранённое число.
  Future<void> save() {
    _timer?.cancel();
    final before = _queue;
    final run = () async {
      Object? failure;
      try {
        await before;
      } catch (e) {
        failure = e;
      }
      for (final id in _wanted.keys.toList()) {
        final quantity = _wanted[id];
        if (quantity == null) continue;
        try {
          if (savedOf(id) != quantity) await send(id, quantity);
          _settle(id, quantity);
        } catch (e) {
          failure ??= e;
          _settle(id, quantity);
          if (!_disposed) onRolledBack();
        }
      }
      if (failure != null) throw failure;
    }();
    _queue = run;
    void idle() {
      if (identical(_queue, run)) _queue = Future.value();
    }

    run.then((_) => idle(), onError: (_) => idle());
    return run;
  }

  /// Пока сохраняли, нажали ещё — новое число остаётся на экране и сохранится следом.
  void _settle(String itemId, double quantity) {
    if (_wanted[itemId] == quantity) _wanted.remove(itemId);
    if (!_disposed) onChanged();
  }

  void _flush() {
    if (_wanted.isEmpty) return;
    save().then((_) {}, onError: (Object e) {
      if (!_disposed) onFailed(e);
    });
  }

  /// Заказ отменён: сохранять больше нечего.
  void clear() {
    _timer?.cancel();
    _wanted.clear();
  }

  /// Экран закрывают: последнее нажатие досылаем.
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _lifecycle.dispose();
    _flush();
  }
}

double _round2(double v) => (v * 100).roundToDouble() / 100;

OrderView withQuantities(OrderView s, Map<String, double> quantities) {
  if (quantities.isEmpty) return s;
  var diff = 0.0;
  final items = [
    for (final i in s.items)
      if (quantities[i.id] case final q? when q != i.quantity)
        () {
          final line = _round2(i.price * (i.actualQuantity ?? q));
          diff += line - i.lineTotal;
          return i.withQuantity(q, line);
        }()
      else
        i,
  ];
  return mergeSelection(s, s, items: items, itemsTotal: _round2(s.itemsTotal + diff), total: _round2(s.total + diff));
}
