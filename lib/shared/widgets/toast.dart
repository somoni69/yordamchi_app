import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'icon3d.dart';

enum ToastTone { neutral, success, error }

/// Глобальный ScaffoldMessenger (подключён в MaterialApp.router) — для тостов вне контекста.
final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

SnackBar _snack(String message, ToastTone tone, {String? actionLabel, VoidCallback? onAction, Duration? duration, bool oneLine = false, int? maxLines}) {
  final (icon, color) = switch (tone) {
    ToastTone.success => (LucideIcons.circleCheck, const Color(0xFF8FD6A9)),
    ToastTone.error => (LucideIcons.circleAlert, const Color(0xFFFFA59C)),
    ToastTone.neutral => (null, AppColors.paper),
  };
  return SnackBar(
    content: Row(
      children: [
        if (icon != null) ...[BrandIcon(icon, size: 18, color: color), const SizedBox(width: 10)],
        Expanded(
          child: Text(
            message,
            maxLines: maxLines,
            overflow: maxLines == null ? null : TextOverflow.ellipsis,
            style: oneLine ? const TextStyle(height: 1.3) : null,
          ),
        ),
      ],
    ),
    duration: duration ?? Duration(milliseconds: tone == ToastTone.error ? 4000 : 2600),
    // С кнопкой тост по умолчанию не исчезает сам — здесь он всегда временный.
    persist: false,
    action: actionLabel == null || onAction == null
        ? null
        : SnackBarAction(label: actionLabel, textColor: AppColors.apricot, onPressed: onAction),
    // до двух строк и не выше 64 px
    padding: oneLine ? const EdgeInsets.only(left: 16) : null,
    showCloseIcon: oneLine,
    closeIconColor: AppColors.paper,
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
  );
}

/// Тост (SnackBar в стиле приложения). [actionLabel] + [onAction] — кнопка справа («Вернуть»).
void showToast(
  BuildContext context,
  String message, {
  ToastTone tone = ToastTone.neutral,
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context) ?? rootScaffoldMessengerKey.currentState;
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(_snack(message, tone, actionLabel: actionLabel, onAction: onAction, duration: duration));
}

/// Убрать показанный тост (например «Вернуть», когда возвращать уже некуда).
void hideToast(BuildContext context) => (ScaffoldMessenger.maybeOf(context) ?? rootScaffoldMessengerKey.currentState)?.hideCurrentSnackBar();

/// Сообщение из чата, пока клиент на другой вкладке: до четырёх строк, длинное висит дольше. Целиком — в чате.
void showChatToast(String message) {
  final long = message.length > 80 || message.contains('\n');
  rootScaffoldMessengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(_snack(message, ToastTone.neutral, maxLines: 4, duration: long ? const Duration(seconds: 6) : null));
}

/// Тост без BuildContext. [oneLine] — коротко, с крестиком, без обрезки («Список №… принят»).
void showGlobalToast(String message, {ToastTone tone = ToastTone.neutral, bool oneLine = false}) {
  rootScaffoldMessengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(_snack(message, tone, oneLine: oneLine, duration: oneLine ? const Duration(seconds: 8) : null));
}
