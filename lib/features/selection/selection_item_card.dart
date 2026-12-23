import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/order.dart';
import '../../shared/widgets/widgets.dart';

/// Позиция подборки: «строка из списка», выбор бренда (если есть варианты), фото, название,
/// цена / ед., старая цена, весовой — пометка, заметка оператора, степпер, сумма; «Заменить» / «Убрать».
class SelectionItemCard extends StatelessWidget {
  const SelectionItemCard({
    super.key,
    required this.item,
    this.busy = false,
    this.onQuantity,
    this.onRemove,
    this.onReplace,
    this.onPickVariant,
  });

  final OrderItem item;
  final bool busy;
  final ValueChanged<double>? onQuantity;
  final VoidCallback? onRemove;
  final VoidCallback? onReplace;
  final ValueChanged<String>? onPickVariant;

  @override
  Widget build(BuildContext context) {
    final i = item;
    final lang = context.lang.code;
    final unit = unitLabel(i.unit, lang);
    final hasOld = i.oldPrice != null && i.oldPrice! > i.price;

    return AnimatedOpacity(
      duration: AppMotion.fast,
      opacity: busy ? 0.6 : 1,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.productCard),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if ((i.sourceLine ?? '').isNotEmpty) ...[
              Text(
                context.t('order.youWrote', {'line': i.sourceLine}),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.text(size: 14, color: AppColors.ink2, height: 1.35),
              ),
              const SizedBox(height: 8),
            ],
            if (!i.custom && i.variants.length >= 2) ...[
              VariantPicker(
                variants: i.variants,
                busy: busy,
                onPick: onPickVariant,
              ),
              const SizedBox(height: 12),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 80, height: 80, child: ImagePlate(url: i.image, padding: 8)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(i.displayName, maxLines: 3, overflow: TextOverflow.ellipsis, style: AppText.cardTitle),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('${money(i.price, lang)} / $unit', style: tabular(AppText.text(size: 14, color: AppColors.ink3))),
                          if (hasOld) Text(money(i.oldPrice, lang), style: AppText.oldPrice),
                        ],
                      ),
                      if (i.isWeighted) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const BrandIcon(LucideIcons.scale, size: 14, color: AppColors.amber),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(context.t('selection.weightNote'), style: AppText.text(size: 13, color: AppColors.amber)),
                            ),
                          ],
                        ),
                      ],
                      if ((i.note ?? '').isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(i.note!, style: AppText.text(size: 13.5, color: AppColors.lapis, height: 1.35)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                QuantityStepper(
                  value: i.quantity,
                  step: i.step,
                  min: i.minQty,
                  suffix: unit,
                  size: StepperSize.sm,
                  disabled: busy || onQuantity == null,
                  onChanged: (v) => onQuantity?.call(v),
                  onRemove: onRemove,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    money(i.lineTotal, lang),
                    textAlign: TextAlign.end,
                    style: tabular(AppText.display(size: 17, weight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Divider(height: 1),
            Row(
              children: [
                if (!i.custom)
                  _ActionButton(icon: LucideIcons.repeat2, label: context.t('selection.replace'), onTap: busy ? null : onReplace),
                _ActionButton(icon: LucideIcons.trash2, label: context.t('selection.remove'), onTap: busy ? null : onRemove),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Выбор бренда внутри позиции подборки: 2 колонки плиток с фото, брендом и ценой.
/// Нажатие заменяет позицию через `PATCH /selections/{token}/items/{itemId}`; порядок не прыгает.
class VariantPicker extends StatelessWidget {
  const VariantPicker({super.key, required this.variants, this.busy = false, this.onPick});

  final List<ItemVariant> variants;
  final bool busy;
  final ValueChanged<String>? onPick;

  @override
  Widget build(BuildContext context) {
    if (variants.length < 2) return const SizedBox.shrink();
    final rows = <Widget>[];
    for (var i = 0; i < variants.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 8));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _VariantTile(
                  variant: variants[i],
                  busy: busy,
                  onTap: onPick == null || busy || variants[i].selected ? null : () => onPick!(variants[i].id),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: i + 1 < variants.length
                    ? _VariantTile(
                        variant: variants[i + 1],
                        busy: busy,
                        onTap: onPick == null || busy || variants[i + 1].selected ? null : () => onPick!(variants[i + 1].id),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.t('selection.chooseVariant'),
          style: AppText.text(size: 14, weight: FontWeight.w600, color: AppColors.ink),
        ),
        const SizedBox(height: 8),
        ...rows,
        const SizedBox(height: 12),
        const Divider(height: 1),
      ],
    );
  }
}

class _VariantTile extends StatelessWidget {
  const _VariantTile({required this.variant, required this.busy, this.onTap});

  final ItemVariant variant;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final v = variant;
    final lang = context.lang.code;
    final hasBrand = (v.brand ?? '').trim().isNotEmpty;
    final radius = BorderRadius.circular(AppRadii.thumb);
    return Semantics(
      button: true,
      selected: v.selected,
      label: '${hasBrand ? v.brand : v.name}, ${money(v.price, lang)}',
      child: Material(
        color: v.selected ? AppColors.lapisSoft : AppColors.paper,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: v.selected ? AppColors.lapis : AppColors.line, width: v.selected ? 1.5 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 68,
                      width: double.infinity,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          NetImage(url: v.thumb, fit: BoxFit.contain, background: Colors.transparent, placeholderIconSize: 20),
                          if (v.selected)
                            Positioned(
                              top: 0,
                              right: 0,
                              child: Container(
                                width: 20,
                                height: 20,
                                decoration: const BoxDecoration(color: AppColors.lapis, shape: BoxShape.circle),
                                child: const Icon(LucideIcons.check, size: 13, color: Colors.white),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      hasBrand ? v.brand!.trim() : v.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.text(size: 13.5, weight: FontWeight.w700, height: 1.2),
                    ),
                    if (hasBrand) ...[
                      const SizedBox(height: 2),
                      Text(
                        v.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.text(size: 12, color: AppColors.ink3, height: 1.25),
                      ),
                    ],
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    money(v.price, lang),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tabular(AppText.text(size: 14, weight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Flexible(
      child: TextButton.icon(
        onPressed: onTap,
        icon: BrandIcon(icon, size: 16),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.ink2,
          minimumSize: const Size(44, 40),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          textStyle: AppText.text(size: 13.5, weight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// Блок «Убрано из подборки» с кнопками «Вернуть».
class RemovedItemsBlock extends StatelessWidget {
  const RemovedItemsBlock({super.key, required this.items, required this.busyIds, required this.onRestore});

  final List<OrderItem> items;
  final Set<String> busyIds;
  final ValueChanged<OrderItem> onRestore;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.productCard),
          side: const BorderSide(color: AppColors.lineStrong),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.t('selection.removed'),
              style: AppText.text(size: 14, weight: FontWeight.w500, color: AppColors.ink3),
            ),
            const SizedBox(height: 4),
            for (final i in items)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      i.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.text(
                        size: 15,
                        color: AppColors.ink3,
                      ).copyWith(decoration: TextDecoration.lineThrough, decorationColor: AppColors.ink3),
                    ),
                  ),
                  busyIds.contains(i.id)
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                        )
                      : TextButton.icon(
                          onPressed: () => onRestore(i),
                          icon: const Icon(LucideIcons.undo2, size: 16),
                          label: Text(context.t('selection.restore')),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.lapis,
                            minimumSize: const Size(44, 40),
                            textStyle: AppText.text(size: 13.5, weight: FontWeight.w600),
                          ),
                        ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Блок «Этого не нашли в магазине» с чипами строк списка.
class NotFoundBlock extends StatelessWidget {
  const NotFoundBlock({super.key, required this.items, this.onWriteOperator});

  final List<OrderItem> items;
  final VoidCallback? onWriteOperator;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(AppRadii.productCard)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.t('selection.notFound'), style: AppText.cardTitle),
          const SizedBox(height: 2),
          Text(context.t('selection.notFoundHint'), style: AppText.text(size: 14, color: AppColors.ink2, height: 1.4)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final i in items)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                    border: Border.all(color: AppColors.line),
                  ),
                  child: Text(i.sourceLine ?? i.name ?? '', style: AppText.text(size: 14, weight: FontWeight.w500, color: AppColors.ink2, height: 1.25)),
                ),
            ],
          ),
          if (onWriteOperator != null) ...[
            const SizedBox(height: 14),
            AppButton(
              key: const ValueKey('sel-write-operator'),
              label: context.t('selection.writeOperator'),
              icon: LucideIcons.messagesSquare,
              variant: AppButtonVariant.soft,
              size: AppButtonSize.lg,
              expand: true,
              onPressed: onWriteOperator,
            ),
          ],
        ],
      ),
    );
  }
}
