import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Шаг заказа или заявки для [StepsBar].
class StepItem {
  const StepItem({required this.label, required this.done, required this.current, this.at = ''});

  final String label;
  final bool done;
  final bool current;

  /// Когда шаг начался — уже готовый текст («14:05»).
  final String at;
}

/// Шаги заказа или заявки: одна строка кружков и под ней текущий шаг со временем.
/// Кружки 28px: текущий — лапис с номером и кольцом lapisSoft; пройденный — лист с галочкой; будущий — рамка lineStrong.
class StepsBar extends StatelessWidget {
  const StepsBar({super.key, required this.steps, required this.semanticsLabel, this.finished = false});

  final List<StepItem> steps;
  final String semanticsLabel;

  /// Всё завершено: последний шаг отмечается галочкой, а не номером.
  final bool finished;

  @override
  Widget build(BuildContext context) {
    if (steps.isEmpty) return const SizedBox.shrink();
    final now = steps.where((s) => s.current).lastOrNull ?? steps.where((s) => s.done).lastOrNull ?? steps.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          label: semanticsLabel,
          child: Row(
            children: [
              for (var i = 0; i < steps.length; i++)
                Expanded(
                  child: _StepDot(
                    index: i,
                    step: steps[i],
                    finished: finished,
                    leftDone: i == 0 ? null : steps[i - 1].done && steps[i].done,
                    rightDone: i == steps.length - 1 ? null : steps[i].done && steps[i + 1].done,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // Для чтения с экрана шаги уже названы у кружков.
        ExcludeSemantics(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: now.label),
                if (now.at.isNotEmpty)
                  TextSpan(
                    text: ' · ${now.at}',
                    style: const TextStyle(fontWeight: FontWeight.w400, color: AppColors.ink2),
                  ),
              ],
            ),
            key: const ValueKey('step-now'),
            textAlign: TextAlign.center,
            style: tabular(AppText.cardTitle),
          ),
        ),
      ],
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({required this.index, required this.step, required this.finished, this.leftDone, this.rightDone});

  final int index;
  final StepItem step;
  final bool finished;

  /// Пройден ли отрезок до соседнего шага; null — соседа нет.
  final bool? leftDone;
  final bool? rightDone;

  Widget _line(bool? done) => Expanded(
    child: Container(
      height: 2,
      color: done == null ? Colors.transparent : (done ? AppColors.leaf : AppColors.line),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final done = step.done && (!step.current || finished);
    final active = step.current && !finished;
    return Semantics(
      label: [step.label, if (step.at.isNotEmpty) step.at].join(', '),
      selected: step.current,
      excludeSemantics: true,
      child: Row(
        children: [
          _line(leftDone),
          const SizedBox(width: 6),
          Container(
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
          ),
          const SizedBox(width: 6),
          _line(rightDone),
        ],
      ),
    );
  }
}
