import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/chat_repo.dart';
import '../../shared/widgets/widgets.dart';
import '../profile/profile_widgets.dart';

/// Кнопка «Уведомить в Telegram» (или отметка «Напишем вам в Telegram», если бот уже привязан).
/// Перечитывает состояние при возврате в приложение из Telegram.
class TelegramNotifyBlock extends ConsumerStatefulWidget {
  const TelegramNotifyBlock({super.key, this.card = false, this.topSpacing = 0});

  /// На экране заказа показывается карточкой; внутри пузыря чата — компактно без рамки.
  final bool card;

  /// Отступ сверху (не добавляется, если блок скрыт).
  final double topSpacing;

  @override
  ConsumerState<TelegramNotifyBlock> createState() => _TelegramNotifyBlockState();
}

class _TelegramNotifyBlockState extends ConsumerState<TelegramNotifyBlock> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      ref.invalidate(notifyStateProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tg = ref.watch(notifyStateProvider).value?.telegram;
    if (tg == null) return const SizedBox.shrink();

    final content = tg.linked
        ? Row(
            key: const ValueKey('notify-telegram-on'),
            mainAxisSize: widget.card ? MainAxisSize.max : MainAxisSize.min,
            children: [
              const BrandIcon(LucideIcons.circleCheck, size: 18, color: AppColors.leaf),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  context.t('notify.telegramOn'),
                  style: AppText.text(size: widget.card ? 15 : 13.5, weight: FontWeight.w600, color: AppColors.leaf),
                ),
              ),
            ],
          )
        : Column(
            key: const ValueKey('notify-telegram'),
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.t('notify.title'),
                style: AppText.text(
                  size: widget.card ? 15.5 : 13.5,
                  weight: FontWeight.w600,
                  color: AppColors.ink,
                  height: 1.3,
                ),
              ),
              SizedBox(height: widget.card ? 10 : 8),
              AppButton(
                label: context.t('notify.telegram'),
                icon: LucideIcons.send,
                variant: AppButtonVariant.soft,
                size: widget.card ? AppButtonSize.md : AppButtonSize.sm,
                expand: widget.card,
                onPressed: () => StoreLinks.open(context, Uri.tryParse(tg.url)),
              ),
            ],
          );

    final Widget result = widget.card ? AppCard(padding: const EdgeInsets.all(14), child: content) : content;
    if (widget.topSpacing <= 0) return result;
    return Padding(padding: EdgeInsets.only(top: widget.topSpacing), child: result);
  }
}
