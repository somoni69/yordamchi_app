import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'app_button.dart';
import 'icon3d.dart';

/// Пустое состояние: иконка в мягком круге, заголовок, текст, действия.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.text,
    this.actions = const [],
    this.padding = const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
  });

  final IconData icon;
  final String title;
  final String? text;

  /// Кнопки (AppButton) под текстом, в столбик.
  final List<Widget> actions;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (Art.forIcon(icon) case final art?)
            Icon3D(art, size: 88)
          else
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(color: AppColors.lapisSoft, shape: BoxShape.circle),
              child: Icon(icon, size: 32, color: AppColors.lapis),
            ),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: AppText.dialogTitle),
          if (text != null) ...[
            const SizedBox(height: 8),
            Text(
              text!,
              textAlign: TextAlign.center,
              style: AppText.text(size: 15, color: AppColors.ink2, height: 1.45),
            ),
          ],
          if (actions.isNotEmpty) ...[const SizedBox(height: 20), ButtonStack(children: actions)],
        ],
      ),
    );
  }
}
