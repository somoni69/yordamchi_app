import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/order.dart';

enum BadgeTone { neutral, lapis, apricot, leaf, amber, pomegranate }

(Color bg, Color fg) badgeColors(BadgeTone tone) => switch (tone) {
  BadgeTone.neutral => (AppColors.surface2, AppColors.ink2),
  BadgeTone.lapis => (AppColors.lapisSoft, AppColors.lapis),
  BadgeTone.apricot => (AppColors.apricot, AppColors.ink),
  BadgeTone.leaf => (AppColors.leafSoft, AppColors.leaf),
  BadgeTone.amber => (AppColors.amberSoft, AppColors.amber),
  BadgeTone.pomegranate => (AppColors.pomegranateSoft, AppColors.pomegranate),
};

/// Чип/бейдж: h24, stadium, padH 10, 12.5/600, иконка с отступом 4.
class AppBadge extends StatelessWidget {
  const AppBadge({super.key, required this.label, this.tone = BadgeTone.neutral, this.icon, this.strike = false});

  final String label;
  final BadgeTone tone;
  final IconData? icon;

  /// Зачёркнутый текст (убрано клиентом).
  final bool strike;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = badgeColors(tone);
    return Container(
      constraints: const BoxConstraints(minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 14, color: fg), const SizedBox(width: 4)],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.badge.copyWith(color: fg, decoration: strike ? TextDecoration.lineThrough : null, decorationColor: fg),
            ),
          ),
        ],
      ),
    );
  }
}

/// Тон бейджа статуса заказа. [listView] — вариант истории заказов (AWAITING_CLIENT amber, прочие активные lapis).
BadgeTone orderStatusTone(OrderStatus s, {bool listView = false}) {
  if (listView) {
    if (s == OrderStatus.cancelled) return BadgeTone.pomegranate;
    if (s == OrderStatus.awaitingClient) return BadgeTone.amber;
    if (s.isActive) return BadgeTone.lapis;
    return BadgeTone.leaf;
  }
  return switch (s) {
    OrderStatus.awaitingClient => BadgeTone.apricot,
    OrderStatus.delivered || OrderStatus.closed => BadgeTone.leaf,
    OrderStatus.cancelled => BadgeTone.pomegranate,
    _ => BadgeTone.lapis,
  };
}

/// Бейдж статуса заказа (текст из `status.*`).
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status, this.listView = false});

  final OrderStatus status;
  final bool listView;

  @override
  Widget build(BuildContext context) => AppBadge(
    label: context.t(status.i18nKey),
    tone: orderStatusTone(status, listView: listView),
  );
}

BadgeTone itemStatusTone(ItemStatus s) => switch (s) {
  ItemStatus.found => BadgeTone.leaf,
  ItemStatus.review => BadgeTone.amber,
  ItemStatus.notFound => BadgeTone.pomegranate,
  ItemStatus.unavailable => BadgeTone.neutral,
  ItemStatus.removed => BadgeTone.neutral,
};

/// Бейдж уверенности подбора позиции (текст из `app.itemStatus.*`).
class ItemStatusBadge extends StatelessWidget {
  const ItemStatusBadge({super.key, required this.status});

  final ItemStatus status;

  @override
  Widget build(BuildContext context) =>
      AppBadge(label: context.t(status.i18nKey), tone: itemStatusTone(status), strike: status == ItemStatus.removed);
}
