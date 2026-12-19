import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'icon3d.dart';

/// Заголовок секции (Geologica 18/600) со ссылкой «Все →» справа.
class SectionTitle extends StatelessWidget {
  const SectionTitle({super.key, required this.title, this.subtitle, this.actionLabel, this.onAction});

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppText.sectionTitle),
              if (subtitle != null) ...[const SizedBox(height: 2), Text(subtitle!, style: AppText.text(size: 13.5, color: AppColors.ink3))],
            ],
          ),
        ),
        if (actionLabel != null && onAction != null)
          InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    actionLabel!,
                    style: AppText.text(size: 14, weight: FontWeight.w500, color: AppColors.lapis),
                  ),
                  const Icon(LucideIcons.chevronRight, size: 16, color: AppColors.lapis),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Белая карточка по токенам: рамка line, радиус 20, padding 16. Не вкладывать карточки друг в друга.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.color, this.onTap});

  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.card);
    return Material(
      color: color ?? AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            ),
    );
  }
}

/// Цветная плашка-подсказка (amber/leaf/pomegranate/lapis) с иконкой.
class InfoBox extends StatelessWidget {
  const InfoBox({super.key, required this.text, this.title, this.icon, this.bg = AppColors.amberSoft, this.fg = AppColors.amber});

  const InfoBox.amber({super.key, required this.text, this.title, this.icon}) : bg = AppColors.amberSoft, fg = AppColors.amber;
  const InfoBox.lapis({super.key, required this.text, this.title, this.icon}) : bg = AppColors.lapisSoft, fg = AppColors.lapis;
  const InfoBox.leaf({super.key, required this.text, this.title, this.icon}) : bg = AppColors.leafSoft, fg = AppColors.leaf;
  const InfoBox.danger({super.key, required this.text, this.title, this.icon}) : bg = AppColors.pomegranateSoft, fg = AppColors.pomegranate;

  final String text;
  final String? title;
  final IconData? icon;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadii.button)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: BrandIcon(icon!, size: 18, color: fg),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Text(
                    title!,
                    style: AppText.text(size: 14.5, weight: FontWeight.w600, color: fg),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(text, style: AppText.text(size: 14, color: fg, height: 1.45)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
