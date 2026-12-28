import 'package:material_ui/material_ui.dart';

import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../data/models/order.dart';
import 'steps_bar.dart';

/// Пять понятных клиенту шагов вместо семи служебных статусов:
/// «Новый» и «Подбор» — «Подбираем товары», «Подтверждён» и «Сборка» — «Собираем пакет».
const _timelineGroups = [
  ('collect', [OrderStatus.listReceived, OrderStatus.picking]),
  ('check', [OrderStatus.awaitingClient]),
  ('assemble', [OrderStatus.confirmed, OrderStatus.assembling]),
  ('courier', [OrderStatus.withCourier]),
  ('delivered', [OrderStatus.delivered]),
];

/// Шкала этапов заказа (5 шагов из `OrderView.timeline`), время — HH:mm Душанбе.
class OrderTimeline extends StatelessWidget {
  const OrderTimeline({super.key, required this.steps, this.finished = false, this.pickup = false});

  final List<TimelineStep> steps;

  /// Доставленный или закрытый заказ: последний этап отмечается галочкой, а не номером.
  final bool finished;

  /// Самовывоз: курьер не ехал, этап называется честно.
  final bool pickup;

  @override
  Widget build(BuildContext context) {
    final grouped = <StepItem>[];
    for (final (key, statuses) in _timelineGroups) {
      final parts = steps.where((s) => statuses.contains(s.status)).toList();
      if (parts.isEmpty) continue;
      grouped.add(
        StepItem(
          label: context.t(pickup && key == 'courier' ? 'order.pickup' : 'order.steps.$key'),
          done: parts.any((s) => s.done),
          current: parts.any((s) => s.current),
          at: timeOnly(parts.map((s) => s.at).whereType<DateTime>().firstOrNull),
        ),
      );
    }
    return StepsBar(steps: grouped, finished: finished, semanticsLabel: context.t('order.timeline'));
  }
}
