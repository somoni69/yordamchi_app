import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/i18n/i18n.dart';
import '../../data/models/order.dart';
import '../../data/repositories/lists_repo.dart';
import '../../shared/widgets/widgets.dart';
import '../chat/chat_controller.dart';
import 'orders_providers.dart';

/// «Отменить заказ №…?» — переспрашиваем и отменяем: со страницы заказа, из «Проверьте заказ» и из чата.
/// [token] — заказ открыт по ссылке: право отменить даёт сама ссылка. null — не отменили.
Future<OrderView?> cancelOrderWithConfirm(
  BuildContext context,
  WidgetRef ref, {
  required String id,
  required int number,
  String? token,
  ValueChanged<bool>? onBusy,
}) async {
  final ok = await showConfirmDialog(
    context,
    icon: LucideIcons.circleX,
    title: context.t('order.cancelTitle', {'n': number}),
    text: context.t('order.cancelText'),
    confirmLabel: context.t('order.cancelConfirm'),
    cancelLabel: context.t('order.keep'),
  );
  if (!ok || !context.mounted) return null;
  onBusy?.call(true);
  final repo = ref.read(listsRepoProvider);
  final reason = context.t('app.flow.order.cancelByClient');
  try {
    return await (token == null ? repo.cancelOrder(id, reason: reason) : repo.cancelSelection(token, reason: reason));
  } catch (e) {
    if (context.mounted) showToast(context, errorText(e), tone: ToastTone.error);
    return null;
  } finally {
    if (context.mounted) {
      // и после ошибки: заказ могли успеть отдать курьеру — показываем, как есть
      ref.invalidate(myOrdersProvider);
      ref.invalidate(chatControllerProvider);
      onBusy?.call(false);
    }
  }
}
