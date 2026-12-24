import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/product.dart';
import 'net_image.dart';
import 'quantity_stepper.dart';

/// Квадратная «тарелка» под фото товара: радиальный градиент #FFF → #F4EFE4, радиус 16.
class ImagePlate extends StatelessWidget {
  const ImagePlate({super.key, required this.url, this.padding = 12, this.radius = AppRadii.imagePlate, this.child});

  final String? url;
  final double padding;
  final double radius;

  /// Слои поверх (чипы скидки и т.п.) — внутри Stack.
  final List<Widget>? child;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: DecoratedBox(
          decoration: const BoxDecoration(gradient: RadialGradient(colors: [Color(0xFFFFFFFF), AppColors.surface2], radius: 0.9)),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Padding(
                padding: EdgeInsets.all(padding),
                child: NetImage(url: url, fit: BoxFit.contain, background: Colors.transparent, placeholderIconSize: 28),
              ),
              ...?child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Карточка товара. Без логики корзины: количество и колбэки передаются снаружи.
class ProductCard extends StatelessWidget {
  const ProductCard({
    super.key,
    required this.product,
    this.quantity = 0,
    this.onTap,
    this.onAdd,
    this.onQuantityChanged,
    this.onRemove,
    this.busy = false,
  });

  final Product product;

  /// Количество в корзине; 0 — показать кнопку «+ В корзину».
  final double quantity;
  final VoidCallback? onTap;
  final VoidCallback? onAdd;
  final ValueChanged<double>? onQuantityChanged;

  /// На минимуме степпер предлагает удалить.
  final VoidCallback? onRemove;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final lang = context.lang.code;
    final p = product;
    final unit = unitLabel(p.unit, lang);
    final discount = p.discountPercent ?? 0;
    final (:title, :size) = splitSize(p.name);

    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.productCard),
        side: const BorderSide(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ImagePlate(
                url: p.thumb ?? p.image,
                child: [
                  if (discount > 0)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: AppColors.apricot, borderRadius: BorderRadius.circular(AppRadii.pill)),
                        child: Text(
                          '−$discount%',
                          style: tabular(AppText.text(size: 12.5, weight: FontWeight.w700, color: AppColors.ink)),
                        ),
                      ),
                    ),
                  if (!p.inStock)
                    Positioned(
                      left: 8,
                      right: 8,
                      bottom: 8,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.surface.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(AppRadii.pill),
                          ),
                          child: Text(
                            context.t('product.outOfStock'),
                            style: AppText.text(size: 12.5, weight: FontWeight.w500, color: AppColors.ink2),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: 6,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: money(p.price, lang), style: AppText.price),
                              TextSpan(text: ' / $unit', style: AppText.priceUnit),
                            ],
                          ),
                        ),
                        if (p.hasDiscount) Text(money(p.oldPrice, lang), style: AppText.oldPrice),
                      ],
                    ),
                    const SizedBox(height: 4),
                    // Место всегда под три строки: карточки в ряду одной высоты.
                    SizedBox(
                      height: (MediaQuery.textScalerOf(context).scale(14.5) * 1.3).ceilToDouble() * 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            semanticsLabel: p.name,
                            maxLines: size.isEmpty ? 3 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.productName,
                          ),
                          if (size.isNotEmpty)
                            ExcludeSemantics(
                              child: Text(
                                size,
                                key: const ValueKey('product-size'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.productName.copyWith(color: AppColors.ink2),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (quantity > 0 && onQuantityChanged != null)
                QuantityStepper(
                  value: quantity,
                  step: p.step,
                  min: p.minQty,
                  suffix: unit,
                  size: StepperSize.sm,
                  expand: true,
                  disabled: busy,
                  onChanged: onQuantityChanged!,
                  onRemove: onRemove,
                )
              else
                _AddPill(label: context.t('product.toCart'), onTap: p.inStock && !busy ? onAdd : null, busy: busy),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddPill extends StatelessWidget {
  const _AddPill({required this.label, this.onTap, this.busy = false});

  final String label;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null && !busy ? 0.5 : 1,
      child: Material(
        color: AppColors.lapisSoft,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 36,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (busy)
                  const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.lapis))
                else
                  const Icon(LucideIcons.plus, size: 16, color: AppColors.lapis),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.text(size: 13.5, weight: FontWeight.w600, color: AppColors.lapis),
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
