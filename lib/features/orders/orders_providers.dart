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

/// Последний заказ для главной (только при существующей сессии). Обновляется по `order:changed`.
final lastOrderProvider = FutureProvider.autoDispose<OrderListItem?>((ref) async {
  ref.watch(localeProvider);
  if (!ref.watch(hasSessionProvider)) return null;
  ref.listen(orderChangedStreamProvider, (_, _) => ref.invalidateSelf());
  final page = await ref.read(listsRepoProvider).orders(page: 1);
  return page.items.isEmpty ? null : page.items.first;
});
