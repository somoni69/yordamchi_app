import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'icon3d.dart';

enum ToastTone { neutral, success, error }

/// Глобальный ScaffoldMessenger (подключён в MaterialApp.router) — для тостов вне контекста.
final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

SnackBar _snack(String message, ToastTone tone) {
  final (icon, color) = switch (tone) {
    ToastTone.success => (LucideIcons.circleCheck, const Color(0xFF8FD6A9)),
    ToastTone.error => (LucideIcons.circleAlert, const Color(0xFFFFA59C)),
    ToastTone.neutral => (null, AppColors.paper),
  };
  return SnackBar(
    content: Row(
      children: [
        if (icon != null) ...[BrandIcon(icon, size: 18, color: color), const SizedBox(width: 10)],
        Expanded(child: Text(message)),
      ],
    ),
    duration: Duration(milliseconds: tone == ToastTone.error ? 4000 : 2600),
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
  );
}

/// Тост (SnackBar в стиле приложения).
void showToast(BuildContext context, String message, {ToastTone tone = ToastTone.neutral}) {
  final messenger = ScaffoldMessenger.maybeOf(context) ?? rootScaffoldMessengerKey.currentState;
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(_snack(message, tone));
}

/// Тост без BuildContext.
void showGlobalToast(String message, {ToastTone tone = ToastTone.neutral}) {
  rootScaffoldMessengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(_snack(message, tone));
}
