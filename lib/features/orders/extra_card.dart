import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/order.dart';
import '../../data/repositories/lists_repo.dart';
import '../../shared/widgets/widgets.dart';
import '../chat/chat_controller.dart';
import 'orders_providers.dart';

/// Товары, дописанные к подтверждённому заказу (№75): пока оператор проверяет — что добавили, потом — цены и новая сумма
/// с ответом «Добавить» или «Не добавлять». Доставка остаётся одна.
class ExtraCard extends ConsumerStatefulWidget {
  const ExtraCard({super.key, required this.order, required this.onChanged});

  /// Заказ, у которого есть `extra`.
  final OrderView order;

  /// Ответ сервера: заказ с новой суммой или прежний.
  final ValueChanged<OrderView> onChanged;

  @override
  ConsumerState<ExtraCard> createState() => _ExtraCardState();
}

class _ExtraCardState extends ConsumerState<ExtraCard> {
  /// Что отправляем: true — «Добавить», false — «Не добавлять», null — ничего.
  bool? _sending;

  /// Сумма, о которой предупредили «изменилась»: оператор прислал другую — предупреждение устарело.
  DateTime? _changedAt;
  bool _changed = false;

  Future<void> _answer(bool confirm) async {
    if (_sending != null) return;
    final o = widget.order;
    setState(() => _sending = confirm);
    try {
      final d = await ref.read(listsRepoProvider).answerExtra(o.token, confirm: confirm, total: confirm ? o.extra!.total : o.total);
      if (mounted) widget.onChanged(d);
    } on PricesChangedException catch (e) {
      if (!mounted) return;
      final now = e.order;
      if (now?.extra == null) {
        // товары закончились, пока клиент думал: карточка исчезнет — говорим, почему
        showToast(context, context.t('extra.gone'), tone: ToastTone.error);
      } else {
        _changed = true;
        _changedAt = now!.extra!.sentAt;
      }
      if (now != null) widget.onChanged(now);
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    } finally {
      if (mounted) {
        setState(() => _sending = null);
        ref.invalidate(myOrdersProvider);
        ref.invalidate(chatControllerProvider);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final extra = o.extra;
    if (extra == null) return const SizedBox.shrink();
    final lang = context.lang.code;
    final sent = extra.sent;
    final rest = extra.rest.map((i) => i.sourceLine ?? i.name ?? '').where((s) => s.isNotEmpty).join(', ');
    final goods = extra.items.fold<double>(0, (sum, i) => sum + i.lineTotal);
    // к новым товарам нужна своя доставка: грузовая — или обычная, если в заказе был только «грузовой» товар
    final fees = ((extra.added - goods) * 100).round() / 100;
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: AppText.text(size: 15, color: AppColors.ink2))),
          const SizedBox(width: 12),
          Text(value, style: tabular(AppText.text(size: 15))),
        ],
      ),
    );
    return Semantics(
      container: true,
      label: context.t('extra.region', {'n': o.number}),
      child: Container(
        key: const ValueKey('order-extra'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.card),
          border: Border.all(color: sent ? AppColors.lapis : AppColors.line, width: sent ? 1.5 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.t(sent ? 'extra.readyTitle' : 'extra.pickingTitle', {'n': o.number}), style: AppText.cardTitle),
            if (_changed && _changedAt == extra.sentAt) ...[
              const SizedBox(height: 10),
              InfoBox.amber(icon: LucideIcons.triangleAlert, text: context.t('extra.changed')),
            ],
            const SizedBox(height: 6),
            for (final i in extra.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    SizedBox(width: 48, height: 48, child: ImagePlate(url: i.image, padding: 4)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(i.displayName, style: AppText.text(size: 15, weight: FontWeight.w600, height: 1.25)),
                          const SizedBox(height: 2),
                          Text(
                            [qty(i.quantity, i.unit, lang), if (sent) money(i.price, lang)].join(' × '),
                            style: tabular(AppText.text(size: 13.5, color: AppColors.ink3)),
                          ),
                          if ((i.note ?? '').isNotEmpty) Text(i.note!, style: AppText.text(size: 13, color: AppColors.lapis)),
                        ],
                      ),
                    ),
                    if (sent) ...[
                      const SizedBox(width: 10),
                      Text(money(i.lineTotal, lang), style: tabular(AppText.text(size: 15, weight: FontWeight.w600))),
                    ],
                  ],
                ),
              ),
            if (rest.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(sent ? context.t('extra.notFound', {'list': rest}) : rest, style: AppText.text(size: 15, color: AppColors.ink2, height: 1.4)),
            ],
            if (sent) ...[
              const Divider(height: 20),
              row(context.t('extra.was'), money(o.total, lang)),
              row(context.t('extra.goods'), '+ ${money(goods, lang)}'),
              if (fees > 0) row(context.t('order.delivery'), '+ ${money(fees, lang)}'),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(child: Text(context.t('extra.total'), style: AppText.cardTitle)),
                  const SizedBox(width: 12),
                  Text(
                    money(extra.total, lang),
                    key: const ValueKey('extra-total'),
                    style: tabular(AppText.display(size: 22, weight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(context.t('extra.hint'), style: AppText.text(size: 13.5, color: AppColors.ink2, height: 1.35)),
              const SizedBox(height: 12),
              AppButton(
                key: const ValueKey('extra-yes'),
                label: context.t('extra.yes'),
                size: AppButtonSize.lg,
                expand: true,
                loading: _sending == true,
                onPressed: _sending == null ? () => _answer(true) : null,
              ),
              const SizedBox(height: 8),
              AppButton(
                key: const ValueKey('extra-no'),
                label: context.t('extra.no'),
                variant: AppButtonVariant.outline,
                size: AppButtonSize.lg,
                expand: true,
                loading: _sending == false,
                onPressed: _sending == null ? () => _answer(false) : null,
              ),
            ] else ...[
              const SizedBox(height: 6),
              Text(context.t('extra.pickingText'), style: AppText.text(size: 14.5, color: AppColors.ink2, height: 1.4)),
            ],
          ],
        ),
      ),
    );
  }
}
