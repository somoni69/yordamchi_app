import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/chat.dart';
import '../../shared/widgets/widgets.dart';
import '../orders/addition_sheet.dart';
import '../orders/orders_providers.dart';
import 'chat_controller.dart';

/// Под сообщением клиента с товарами, пока его заказ подбирают: «Добавить к заказу №…» или «Новый заказ».
/// После ответа — ссылка на заказ, куда товары попали.
class AdditionButtons extends ConsumerStatefulWidget {
  const AdditionButtons({super.key, required this.message, this.onOpenOrder});

  final ChatMessage message;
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
              context.t(m.canAdd ? 'addition.ask' : 'addition.closed', {'n': n}),
              style: AppText.text(size: 15, color: AppColors.ink, height: 1.4),
            ),
            const SizedBox(height: 12),
            if (m.canAdd) ...[
              AppButton(
                label: context.t('addition.add', {'n': n}),
                size: AppButtonSize.md,
                expand: true,
                loading: _sending == AdditionChoice.add,
                onPressed: busy ? null : () => _answer(AdditionChoice.add),
              ),
              const SizedBox(height: 8),
            ],
            AppButton(
              label: context.t('addition.new'),
              variant: AppButtonVariant.outline,
              size: AppButtonSize.md,
              expand: true,
              loading: _sending == AdditionChoice.newOrder,
              onPressed: busy ? null : () => _answer(AdditionChoice.newOrder),
            ),
          ],
        ),
      ),
    );
  }
}
