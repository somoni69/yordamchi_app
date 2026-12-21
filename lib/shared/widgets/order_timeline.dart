import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/order.dart';

/// Пять понятных клиенту шагов вместо семи служебных статусов:
/// «Новый» и «Подбор» — «Собираем товары», «Подтверждён» и «Сборка» — «Собираем заказ».
const _timelineGroups = [
  ('collect', [OrderStatus.listReceived, OrderStatus.picking]),
  ('check', [OrderStatus.awaitingClient]),
  ('assemble', [OrderStatus.confirmed, OrderStatus.assembling]),
  ('courier', [OrderStatus.withCourier]),
  ('delivered', [OrderStatus.delivered]),
];

class _GroupedStep {
  const _GroupedStep({required this.key, required this.done, required this.current, this.at});

  final String key;
  final bool done;
  final bool current;
  final DateTime? at;
}

/// Вертикальная шкала этапов заказа (5 шагов из `OrderView.timeline`), время — HH:mm Душанбе.
/// Кружки 28px: текущий — лапис с номером и кольцом lapisSoft; пройденный — лист с галочкой; будущий — рамка lineStrong.
class OrderTimeline extends StatelessWidget {
  const OrderTimeline({super.key, required this.steps, this.finished = false});

  final List<TimelineStep> steps;

  /// Доставленный или закрытый заказ: последний этап отмечается галочкой, а не номером.
  final bool finished;

  List<_GroupedStep> _groupSteps() {
    final grouped = <_GroupedStep>[];
    for (final (key, statuses) in _timelineGroups) {
      final parts = steps.where((s) => statuses.contains(s.status)).toList();
      if (parts.isEmpty) continue;
      grouped.add(
        _GroupedStep(
          key: key,
          done: parts.any((s) => s.done),
          current: parts.any((s) => s.current),
          at: parts.map((s) => s.at).whereType<DateTime>().firstOrNull,
        ),
      );
    }
    return grouped;
  }

  @override
  Widget build(BuildContext context) {
    final grouped = _groupSteps();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < grouped.length; i++)
          _StepRow(
            index: i,
            step: grouped[i],
            finished: finished,
            isLast: i == grouped.length - 1,
            nextDone: i + 1 < grouped.length && grouped[i + 1].done,
          ),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.index, required this.step, required this.finished, required this.isLast, required this.nextDone});

  final int index;
  final _GroupedStep step;
  final bool finished;
  final bool isLast;
  final bool nextDone;

  @override
  Widget build(BuildContext context) {
    final current = step.current;
    final done = step.done && (!current || finished);
    final active = current && !finished;
    final circle = Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: active ? AppColors.lapis : (done ? AppColors.leaf : AppColors.surface),
        border: Border.all(color: active ? AppColors.lapis : (done ? AppColors.leaf : AppColors.lineStrong), width: 2),
        boxShadow: active ? const [BoxShadow(color: AppColors.lapisSoft, spreadRadius: 4)] : null,
      ),
      alignment: Alignment.center,
      child: done
          ? const Icon(LucideIcons.check, size: 15, color: Colors.white)
          : Text(
              '${index + 1}',
              style: tabular(AppText.text(size: 12.5, weight: FontWeight.w700, color: active ? Colors.white : AppColors.ink3, height: 1)),
            ),
    );

    final time = timeOnly(step.at);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 36,
            child: Column(
              children: [
                const SizedBox(height: 2),
                circle,
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: step.done && nextDone ? AppColors.leaf : AppColors.line,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 6, bottom: isLast ? 0 : 18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      context.t('order.steps.${step.key}'),
                      style: AppText.text(
                        size: 15,
                        weight: active ? FontWeight.w600 : FontWeight.w500,
                        color: current || done ? AppColors.ink : AppColors.ink3,
                        height: 1.3,
                      ),
                    ),
                  ),
                  if (time.isNotEmpty) Text(time, style: tabular(AppText.caption)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
