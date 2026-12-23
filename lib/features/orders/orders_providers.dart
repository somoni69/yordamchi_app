import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/session.dart';
import '../../core/i18n/i18n.dart';
import '../../core/realtime/realtime.dart';
import '../../data/models/order.dart';
import '../../data/repositories/lists_repo.dart';

/// Есть ли сохранённая сессия (гостевая или подтверждённая). Гостя ради этого не создаём.
final hasSessionProvider = Provider<bool>((ref) {
  ref.watch(sessionProvider);
  return ref.watch(sessionStoreProvider).hasSession;
});

const Duration _ordersPoll = Duration(seconds: 30);

/// Последние заказы клиента (только при существующей сессии): карточка текущего заказа и «Повторить» на главной.
/// Обновляется по `order:changed`, после обрыва связи — из `app.dart` и раз в полминуты: сокет на телефоне рвётся незаметно.
final myOrdersProvider = FutureProvider.autoDispose<List<OrderListItem>>((ref) async {
  ref.watch(localeProvider);
  if (!ref.watch(hasSessionProvider)) return const [];
  ref.listen(orderChangedStreamProvider, (_, _) => ref.invalidateSelf());
  final poll = Timer.periodic(_ordersPoll, (_) {
    // свёрнутое приложение сервер не опрашивает
    final app = WidgetsBinding.instance.lifecycleState;
    if (app == null || app == AppLifecycleState.resumed) ref.invalidateSelf();
  });
  ref.onDispose(poll.cancel);
  final page = await ref.read(listsRepoProvider).orders(page: 1);
  return page.items;
});

/// Самый новый заказ. Обновлять — через [myOrdersProvider].
final lastOrderProvider = FutureProvider.autoDispose<OrderListItem?>((ref) async => (await ref.watch(myOrdersProvider.future)).firstOrNull);

/// Важнее всего то, что ждёт клиента (подтвердить товары), потом курьер в пути, потом самый новый заказ.
List<OrderListItem> activeOrdersByUrgency(List<OrderListItem> orders) {
  int rank(OrderListItem o) => switch (o.status) {
    OrderStatus.awaitingClient => 0,
    OrderStatus.withCourier => 1,
    _ => 2,
  };
  final active = orders.where((o) => o.status.isActive).toList();
  return [
    for (var r = 0; r <= 2; r++) ...active.where((o) => rank(o) == r),
  ];
}

/// Последний выполненный заказ, который можно повторить.
OrderListItem? repeatableOrder(List<OrderListItem> orders) =>
    orders.where((o) => o.canRepeat && (o.status == OrderStatus.delivered || o.status == OrderStatus.closed)).firstOrNull;
