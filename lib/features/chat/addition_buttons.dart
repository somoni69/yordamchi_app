import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/chat.dart';
import '../../data/models/order.dart';
import '../../shared/widgets/widgets.dart';
import '../orders/addition_sheet.dart';
import '../orders/orders_providers.dart';
import 'chat_controller.dart';

/// Под сообщением клиента с товарами, пока прежний заказ не доставлен: «Добавить к заказу №…» или «Новый заказ»;
/// курьер уже едет — «Сделать новый заказ» или «Отмена».
/// После ответа — ссылка на заказ, куда товары попали.
class AdditionButtons extends ConsumerStatefulWidget {
  const AdditionButtons({super.key, required this.message, this.cancelled = false, this.deliveryFee, this.onOpenOrder});

  final ChatMessage message;

  /// Заказ, к которому хотели добавить, отменён.
  final bool cancelled;
  final double? deliveryFee;
  final ValueChanged<String>? onOpenOrder;

  @override
  ConsumerState<AdditionButtons> createState() => _AdditionButtonsState();
}

class _AdditionButtonsState extends ConsumerState<AdditionButtons> {
  AdditionChoice? _sending;

  Future<void> _answer(AdditionChoice choice) async {
    setState(() => _sending = choice);
    try {
      await ref.read(chatControllerProvider.notifier).answerAddition(widget.message.id, choice);
      if (mounted) ref.invalidate(myOrdersProvider);
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.message.meta!;
    final n = m.orderNumber ?? '';
    if (m.state == 'added' || m.state == 'new') {
      final id = m.resultOrderId ?? m.orderId!;
      return AppButton(
        label: context.t(m.state == 'added' ? 'addition.added' : 'addition.created', {'n': m.resultOrderNumber ?? n}),
        variant: AppButtonVariant.ghost,
        size: AppButtonSize.sm,
        trailingIcon: LucideIcons.arrowRight,
        onPressed: widget.onOpenOrder == null ? null : () => widget.onOpenOrder!(id),
      );
    }
    if (m.state == 'dismissed') {
      return Padding(
        padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
        child: Text(context.t('addition.dismissed'), style: AppText.text(size: 13, color: AppColors.ink2)),
      );
    }
    // заказа уже нет: отменён или доставлен — остаётся только новый
    final gone = widget.cancelled || (!m.canAdd && m.mode != AdditionMode.courier);
    final texts = additionTexts(context, m.mode, n, widget.deliveryFee);
    final add = gone ? null : texts.add;
    final busy = _sending != null || m.state == 'working';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: AppCard(
        key: const ValueKey('chat-addition'),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              gone ? context.t(widget.cancelled ? 'addition.cancelled' : 'addition.closed', {'n': n}) : '${texts.title}. ${texts.text}',
              style: AppText.text(size: 15, color: AppColors.ink, height: 1.4),
            ),
            const SizedBox(height: 12),
            if (add != null) ...[
              AppButton(
                label: add,
                size: AppButtonSize.md,
                expand: true,
                loading: _sending == AdditionChoice.add,
                onPressed: busy ? null : () => _answer(AdditionChoice.add),
              ),
              const SizedBox(height: 8),
            ],
            AppButton(
              label: gone ? context.t('addition.new') : texts.fresh,
              variant: add != null ? AppButtonVariant.outline : AppButtonVariant.primary,
              size: AppButtonSize.md,
              expand: true,
              loading: _sending == AdditionChoice.newOrder,
              onPressed: busy ? null : () => _answer(AdditionChoice.newOrder),
            ),
            if (!gone && add == null) ...[
              const SizedBox(height: 8),
              AppButton(
                label: context.t('common.cancel'),
                variant: AppButtonVariant.outline,
                size: AppButtonSize.md,
                expand: true,
                loading: _sending == AdditionChoice.dismiss,
                onPressed: busy ? null : () => _answer(AdditionChoice.dismiss),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
