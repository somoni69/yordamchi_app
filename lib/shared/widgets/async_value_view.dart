import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/i18n/i18n.dart';
import 'app_button.dart';
import 'empty_state.dart';

/// Отрисовка AsyncValue: загрузка → спиннер, ошибка → текст + «Повторить», данные → [data].
/// При перезагрузке с имеющимися данными показывает данные (без мигания).
class AsyncValueView<T> extends StatelessWidget {
  const AsyncValueView({super.key, required this.value, required this.data, this.loading, this.error, this.onRetry});

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final Widget? loading;

  /// Свой виджет ошибки (иначе стандартный).
  final Widget Function(Object error)? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (value.hasValue) return data(value.requireValue);
    if (value.hasError) {
      final e = value.error!;
      if (error != null) return error!(e);
      return Center(
        child: ErrorView(error: e, onRetry: onRetry),
      );
    }
    return loading ??
        const Center(
          child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()),
        );
  }
}

/// Блок ошибки с кнопкой повтора.
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry, this.title});

  final Object error;
  final VoidCallback? onRetry;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final network = error is ApiException && (error as ApiException).isNetwork;
    return EmptyState(
      icon: network ? LucideIcons.wifiOff : LucideIcons.circleAlert,
      title: title ?? context.t('app.common.errorTitle'),
      text: errorText(error),
      actions: [
        if (onRetry != null)
          AppButton(
            label: context.t('app.common.retry'),
            icon: LucideIcons.refreshCw,
            variant: AppButtonVariant.outline,
            onPressed: onRetry,
          ),
      ],
    );
  }
}
