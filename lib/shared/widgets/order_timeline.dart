import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/order.dart';

/// Вертикальная шкала этапов заказа (7 шагов из `OrderView.timeline`), время — HH:mm Душанбе.
/// Кружки 28px: текущий — лапис с номером и кольцом lapisSoft; пройденный — лист с галочкой; будущий — рамка lineStrong.
class OrderTimeline extends StatelessWidget {
  const OrderTimeline({super.key, required this.steps});

  final List<TimelineStep> steps;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < steps.length; i++)
          _StepRow(index: i, step: steps[i], isLast: i == steps.length - 1, nextDone: i + 1 < steps.length && steps[i + 1].done),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.index, required this.step, required this.isLast, required this.nextDone});

  final int index;
  final TimelineStep step;
  final bool isLast;
  final bool nextDone;

  @override
  Widget build(BuildContext context) {
    final current = step.current;
    final done = step.done && !current;
    final circle = Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: current ? AppColors.lapis : (done ? AppColors.leaf : AppColors.surface),
        border: Border.all(color: current ? AppColors.lapis : (done ? AppColors.leaf : AppColors.lineStrong), width: 2),
        boxShadow: current ? const [BoxShadow(color: AppColors.lapisSoft, spreadRadius: 4)] : null,
      ),
      alignment: Alignment.center,
      child: done
          ? const Icon(LucideIcons.check, size: 15, color: Colors.white)
          : Text(
              '${index + 1}',
              style: tabular(AppText.text(size: 12.5, weight: FontWeight.w700, color: current ? Colors.white : AppColors.ink3, height: 1)),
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
                      context.t(step.status.i18nKey),
                      style: AppText.text(
                        size: 15,
                        weight: current ? FontWeight.w600 : FontWeight.w500,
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
