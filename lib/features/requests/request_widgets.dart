import 'package:material_ui/material_ui.dart';

import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../data/models/service_request.dart';
import '../../shared/widgets/app_badge.dart';
import '../../shared/widgets/steps_bar.dart';

BadgeTone requestStatusTone(RequestStatus s) => switch (s) {
  RequestStatus.newRequest => BadgeTone.apricot,
  RequestStatus.clarifying => BadgeTone.amber,
  RequestStatus.assigned || RequestStatus.inProgress => BadgeTone.lapis,
  RequestStatus.answered || RequestStatus.done => BadgeTone.leaf,
  RequestStatus.cancelled => BadgeTone.neutral,
};

/// Бейдж статуса заявки в списке: те же названия, что у шагов на её странице.
class RequestStatusBadge extends StatelessWidget {
  const RequestStatusBadge({super.key, required this.status, required this.isAddress});

  final RequestStatus status;
  final bool isAddress;

  @override
  Widget build(BuildContext context) {
    final step = (isAddress ? addressSteps : requestSteps).where((s) => s.$2.contains(status)).firstOrNull;
    return AppBadge(
      label: context.t(step == null ? 'request.cancelledTitle' : 'request.steps.${step.$1}'),
      tone: requestStatusTone(status),
    );
  }
}

/// Шкала этапов заявки (4 шага) — одной строкой, как у заказа.
class RequestTimeline extends StatelessWidget {
  const RequestTimeline({super.key, required this.request});

  final ServiceRequest request;

  /// Заявку могли вернуть в работу — берём последнее время шага.
  DateTime? _at(RequestStatus s) => request.history.where((h) => h.status == s).lastOrNull?.at;

  @override
  Widget build(BuildContext context) {
    final steps = request.isAddress ? addressSteps : requestSteps;
    final current = steps.indexWhere((s) => s.$2.contains(request.status));
    if (current < 0) return const SizedBox.shrink();
    return StepsBar(
      finished: request.status == RequestStatus.done,
      semanticsLabel: context.t('request.timeline'),
      steps: [
        for (final (i, (key, statuses)) in steps.indexed)
          StepItem(
            label: context.t('request.steps.$key'),
            done: i <= current,
            current: i == current,
            at: i <= current ? shortWhen(_at(statuses.first), context.lang.code) : '',
          ),
      ],
    );
  }
}
