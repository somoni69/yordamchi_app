import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/service_request.dart';
import '../../shared/widgets/app_badge.dart';

BadgeTone requestStatusTone(RequestStatus s) => switch (s) {
  RequestStatus.newRequest => BadgeTone.apricot,
  RequestStatus.clarifying => BadgeTone.amber,
  RequestStatus.assigned || RequestStatus.inProgress => BadgeTone.lapis,
  RequestStatus.answered || RequestStatus.done => BadgeTone.leaf,
  RequestStatus.cancelled => BadgeTone.pomegranate,
};

/// Бейдж статуса заявки.
class RequestStatusBadge extends StatelessWidget {
  const RequestStatusBadge({super.key, required this.status, this.label});

  final RequestStatus status;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final text = (label ?? '').trim().isNotEmpty ? label!.trim() : context.t('request.status.${status.api}');
    return AppBadge(label: text, tone: requestStatusTone(status));
  }
}

/// Шкала этапов заявки (5 шагов): пройденные — галочка, текущий — лазурит, будущие — серые.
class RequestTimeline extends StatelessWidget {
  const RequestTimeline({super.key, required this.request});

  final ServiceRequest request;

  DateTime? _stepTime(RequestStatus s) {
    for (var i = request.history.length - 1; i >= 0; i--) {
      if (request.history[i].status == s) return request.history[i].at;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final address = request.isAddress;
    final steps = address ? addressTimelineSteps : requestTimelineSteps;
    final current = steps.indexOf(request.status);
    final lang = context.lang.code;
    return Semantics(
      label: context.t('request.timeline'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            _StepRow(
              index: i,
              isLast: i == steps.length - 1,
              done: i < current || (i == current && steps[i] == RequestStatus.done),
              isCurrent: i == current && steps[i] != RequestStatus.done,
              lineActive: i < current,
              label: address && steps[i] == RequestStatus.done
                  ? context.t('addr.closed')
                  : context.t('request.status.${steps[i].api}'),
              when: dateTime(_stepTime(steps[i]), lang),
            ),
          ],
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.index,
    required this.isLast,
    required this.done,
    required this.isCurrent,
    required this.lineActive,
    required this.label,
    required this.when,
  });

  final int index;
  final bool isLast;
  final bool done;
  final bool isCurrent;
  final bool lineActive;
  final String label;
  final String when;

  @override
  Widget build(BuildContext context) {
    final circleBg = isCurrent ? AppColors.lapis : (done ? AppColors.leaf : AppColors.surface);
    final circleBorder = isCurrent ? AppColors.lapis : (done ? AppColors.leaf : AppColors.lineStrong);
    final textColor = isCurrent ? AppColors.ink : (done ? AppColors.ink2 : AppColors.ink3);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: circleBg,
                    shape: BoxShape.circle,
                    border: Border.all(color: circleBorder, width: 2),
                  ),
                  alignment: Alignment.center,
                  child: done
                      ? const Icon(LucideIcons.check, size: 14, color: Colors.white)
                      : Text(
                          '${index + 1}',
                          style: tabular(
                            AppText.text(size: 12, weight: FontWeight.w700, color: isCurrent ? Colors.white : AppColors.ink3),
                          ),
                        ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: lineActive ? AppColors.leaf : AppColors.line,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 3, bottom: isLast ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: AppText.text(size: 14.5, weight: isCurrent ? FontWeight.w600 : FontWeight.w500, color: textColor),
                  ),
                  if (when.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(when, style: tabular(AppText.caption)),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
