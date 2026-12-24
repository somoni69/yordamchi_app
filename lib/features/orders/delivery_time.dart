import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/order.dart';
import '../../shared/widgets/icon3d.dart';

/// Когда привезут — одной фразой: «Привезём к 17:30», «Время доставки сообщит оператор» или «Задерживаемся…».
String deliveryEtaText(BuildContext context, DeliveryEta eta, DateTime now) {
  final lang = context.lang.code;
  final at = eta.at;
  if (eta.late) return context.t('order.time.late');
  if (at == null) return context.t('order.time.unknown');
  return dateOnly(at, lang) == dateOnly(now, lang)
      ? context.t('order.time.at', {'time': timeOnly(at)})
      : context.t('order.time.atDay', {'time': timeOnly(at), 'day': dateOnly(at, lang)});
}

enum DeliveryTimeStyle {
  /// Строка с часами рядом с суммой.
  line,

  /// То же мельче и без часов: карточка на главной, нижняя панель.
  small,

  /// По центру экрана: часы стоят прямо перед первым словом.
  center,

  /// Крупно на странице заказа, пока его собирают и везут.
  banner,
}

/// Время доставки заказа. До подтверждения срок «через час» считается от этой минуты, поэтому текст обновляется сам.
/// Говорить о времени рано или поздно — ничего.
class DeliveryTimeView extends StatefulWidget {
  const DeliveryTimeView({super.key, required this.plan, this.style = DeliveryTimeStyle.line, this.padding = EdgeInsets.zero});

  final DeliveryPlan? plan;
  final DeliveryTimeStyle style;
  final EdgeInsets padding;

  @override
  State<DeliveryTimeView> createState() => _DeliveryTimeViewState();
}

class _DeliveryTimeViewState extends State<DeliveryTimeView> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && widget.plan != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final eta = widget.plan?.eta(now);
    if (eta == null) return const SizedBox.shrink();
    final text = deliveryEtaText(context, eta, now);
    final color = eta.late ? AppColors.amber : (eta.at != null ? AppColors.ink : AppColors.ink2);
    final weight = eta.late || eta.at != null ? FontWeight.w600 : FontWeight.w400;
    final child = switch (widget.style) {
      DeliveryTimeStyle.small => Text(text, style: tabular(AppText.text(size: 13.5, weight: weight, color: color, height: 1.3))),
      DeliveryTimeStyle.line => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: BrandIcon(LucideIcons.clock, size: 18, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: tabular(AppText.text(size: 15, weight: weight, color: color, height: 1.35)))),
        ],
      ),
      DeliveryTimeStyle.center => Text.rich(
        TextSpan(
          children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: BrandIcon(LucideIcons.clock, size: 18, color: color),
              ),
            ),
            TextSpan(text: text),
          ],
        ),
        textAlign: TextAlign.center,
        style: tabular(AppText.text(size: 16, weight: weight, color: color, height: 1.4)),
      ),
      DeliveryTimeStyle.banner => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: eta.late ? AppColors.amberSoft : AppColors.lapisSoft,
          borderRadius: BorderRadius.circular(AppRadii.card),
        ),
        child: Row(
          children: [
            const Icon3D(Art.clock, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Text(text, style: tabular((eta.at != null ? AppText.pageTitle : AppText.cardTitle).copyWith(color: eta.late ? AppColors.amber : AppColors.ink))),
            ),
          ],
        ),
      ),
    };
    return Padding(
      key: const ValueKey('delivery-time'),
      padding: widget.padding,
      child: child,
    );
  }
}
