import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import '../cart/cart_controller.dart';
import 'product_pager.dart';

/// Отступ между карточками сетки.
const double kGridGap = 10;

/// Высота карточки товара по ширине колонки: квадрат фото + блок цены/названия/кнопки.
double productCardExtent(BuildContext context, double tileWidth) =>
    tileWidth + MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4).scale(176);

/// Карточка товара, связанная с корзиной.
class CartProductCard extends ConsumerWidget {
  const CartProductCard({super.key, required this.product});

  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final qty = ref.watch(cartQtyProvider(product.id));
    final cart = ref.read(cartProvider.notifier);
    return ProductCard(
      product: product,
      quantity: qty,
      onTap: () => context.push(AppRoutes.product(product.slug)),
      onAdd: () => cart.add(product),
      onQuantityChanged: (v) => cart.setQty(product.id, v),
      onRemove: () => cart.remove(product.id),
    );
  }
}

/// Сетка товаров в 2 колонки (sliver). Ряды подстраиваются по высоте под содержимое
/// (длинные цены/названия, крупный шрифт) — карточки в ряду одной высоты, без переполнения.
/// [onNearEnd] вызывается, когда показаны последние карточки.
class ProductSliverGrid extends StatelessWidget {
  const ProductSliverGrid({super.key, required this.products, this.onNearEnd});

  final List<Product> products;
  final VoidCallback? onNearEnd;

  @override
  Widget build(BuildContext context) {
    final rows = (products.length + 1) ~/ 2;
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      sliver: SliverList.builder(
        itemCount: rows,
        itemBuilder: (context, r) {
          if (onNearEnd != null && r >= rows - 2) Future.microtask(onNearEnd!);
          final a = products[r * 2];
          final b = r * 2 + 1 < products.length ? products[r * 2 + 1] : null;
          return Padding(
            padding: EdgeInsets.only(bottom: r == rows - 1 ? 0 : kGridGap),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: CartProductCard(key: ValueKey(a.id), product: a),
                  ),
                  const SizedBox(width: kGridGap),
                  Expanded(
                    child: b == null ? const SizedBox.shrink() : CartProductCard(key: ValueKey(b.id), product: b),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Скелетон сетки при первой загрузке.
class ProductGridSkeleton extends StatelessWidget {
  const ProductGridSkeleton({super.key, this.count = 6});

  final int count;

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      sliver: SliverLayoutBuilder(
        builder: (context, c) {
          final tile = (c.crossAxisExtent - kGridGap) / 2;
          return SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: kGridGap,
              crossAxisSpacing: kGridGap,
              mainAxisExtent: productCardExtent(context, tile),
            ),
            delegate: SliverChildBuilderDelegate((_, _) => const _SkeletonCard(), childCount: count),
          );
        },
      ),
    );
  }
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard();

  @override
  Widget build(BuildContext context) {
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(6)),
    );
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.productCard),
        border: Border.all(color: AppColors.line),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: c.maxWidth,
                decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(AppRadii.imagePlate)),
              ),
              const SizedBox(height: 12),
              bar(c.maxWidth * 0.55, 16),
              const SizedBox(height: 8),
              bar(c.maxWidth * 0.9, 12),
              const SizedBox(height: 6),
              bar(c.maxWidth * 0.6, 12),
              const Spacer(),
              Container(
                height: 36,
                decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(AppRadii.pill)),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Фильтры ленты: сортировка + «Со скидкой» + «В наличии».
@immutable
class CatalogFilters {
  const CatalogFilters({this.sort, this.promo = false, this.inStock = false});

  /// null — по умолчанию (popular, а при поиске — по совпадению).
  final String? sort;
  final bool promo;
  final bool inStock;

  bool get isActive => sort != null || promo || inStock;

  CatalogFilters copyWith({String? Function()? sort, bool? promo, bool? inStock}) =>
      CatalogFilters(sort: sort == null ? this.sort : sort(), promo: promo ?? this.promo, inStock: inStock ?? this.inStock);

  ProductQuery toQuery({String? q, String? category}) =>
      ProductQuery(q: q, category: category, sort: sort, promo: promo ? true : null, inStock: inStock ? true : null);
}

/// Панель фильтров: все кнопки видны сразу (переносятся на новую строку, без горизонтальной прокрутки). [searching] — по умолчанию сортировка «по совпадению».
class FilterBar extends StatelessWidget {
  const FilterBar({super.key, required this.filters, required this.onChanged, this.searching = false});

  final CatalogFilters filters;
  final ValueChanged<CatalogFilters> onChanged;
  final bool searching;

  @override
  Widget build(BuildContext context) {
    final defaultSort = searching ? null : 'popular';
    final current = filters.sort ?? defaultSort;
    final sortKey = current == null
        ? 'catalog.sortRelevance'
        : catalogSorts.firstWhere((s) => s.$1 == current, orElse: () => catalogSorts.first).$2;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _Pill(
            icon: LucideIcons.arrowUpDown,
            label: context.t(sortKey),
            trailing: LucideIcons.chevronDown,
            semanticsLabel: '${context.t('catalog.sort')}: ${context.t(sortKey)}',
            onTap: () async {
              final picked = await showSortSheet(context, current: current, searching: searching);
              if (picked == null) return;
              final value = picked.isEmpty ? null : picked;
              onChanged(filters.copyWith(sort: () => value == defaultSort ? null : value));
            },
          ),
          _Pill(
            icon: LucideIcons.percent,
            label: context.t('catalog.onlyPromo'),
            selected: filters.promo,
            bg: AppColors.apricotSoft,
            fg: const Color(0xFF8A4B00),
            selectedBg: AppColors.apricot,
            selectedFg: AppColors.ink,
            onTap: () => onChanged(filters.copyWith(promo: !filters.promo)),
          ),
          _Pill(
            icon: LucideIcons.packageCheck,
            label: context.t('catalog.onlyInStock'),
            selected: filters.inStock,
            bg: AppColors.leafSoft,
            fg: AppColors.leaf,
            selectedBg: AppColors.leaf,
            selectedFg: Colors.white,
            onTap: () => onChanged(filters.copyWith(inStock: !filters.inStock)),
          ),
          if (filters.isActive) TextButton(onPressed: () => onChanged(const CatalogFilters()), child: Text(context.t('catalog.reset'))),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.onTap,
    this.icon,
    this.trailing,
    this.selected = false,
    this.bg = AppColors.surface,
    this.fg = AppColors.ink2,
    this.selectedBg = AppColors.ink,
    this.selectedFg = Colors.white,
    this.semanticsLabel,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final IconData? trailing;
  final bool selected;
  final Color bg;
  final Color fg;
  final Color selectedBg;
  final Color selectedFg;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final b = selected ? selectedBg : bg;
    final f = selected ? selectedFg : fg;
    final bordered = b == AppColors.surface;
    return Semantics(
      button: true,
      selected: selected,
      onTap: semanticsLabel != null ? onTap : null,
      label: semanticsLabel,
      excludeSemantics: semanticsLabel != null,
      child: Material(
        color: b,
        shape: StadiumBorder(side: bordered ? const BorderSide(color: AppColors.line) : BorderSide.none),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(selected ? LucideIcons.check : icon, size: 16, color: f), const SizedBox(width: 6)],
                Text(
                  label,
                  style: AppText.text(size: 14, weight: FontWeight.w600, color: f),
                ),
                if (trailing != null) ...[const SizedBox(width: 4), Icon(trailing, size: 16, color: f)],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Шторка выбора сортировки. Возвращает код сортировки ('' — по совпадению) или null (закрыли).
Future<String?> showSortSheet(BuildContext context, {String? current, bool searching = false}) {
  return showAppBottomSheet<String>(
    context,
    title: context.t('catalog.sort'),
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (searching) _SortRow(label: ctx.t('catalog.sortRelevance'), selected: current == null, value: ''),
        for (final s in catalogSorts) _SortRow(label: ctx.t(s.$2), selected: current == s.$1, value: s.$1),
      ],
    ),
  );
}

class _SortRow extends StatelessWidget {
  const _SortRow({required this.label, required this.selected, required this.value});

  final String label;
  final bool selected;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: () => Navigator.of(context).pop(value),
        borderRadius: BorderRadius.circular(AppRadii.button),
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: selected ? AppColors.lapisSoft : null, borderRadius: BorderRadius.circular(AppRadii.button)),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: AppText.text(
                    size: 15.5,
                    weight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? AppColors.lapis : AppColors.ink,
                  ),
                ),
              ),
              if (selected) const Icon(LucideIcons.check, size: 20, color: AppColors.lapis),
            ],
          ),
        ),
      ),
    );
  }
}

/// Чип категории (активный — ink/white) со счётчиком товаров.
class CategoryChip extends StatelessWidget {
  const CategoryChip({super.key, required this.label, this.count, this.selected = false, required this.onTap});

  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : AppColors.ink2;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.ink : AppColors.surface,
        shape: StadiumBorder(side: selected ? BorderSide.none : const BorderSide(color: AppColors.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  label,
                  style: AppText.text(size: 14, weight: FontWeight.w500, color: fg),
                ),
                if (count != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    '$count',
                    style: tabular(AppText.text(size: 12.5, color: selected ? Colors.white.withValues(alpha: 0.7) : AppColors.ink3)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Лента товаров с пагинацией, пустым состоянием и ошибками — набор sliver'ов для CustomScrollView.
List<Widget> pagedProductSlivers(BuildContext context, WidgetRef ref, ProductQuery query, {VoidCallback? onSendList}) {
  final provider = productPagerProvider(query);
  final value = ref.watch(provider);
  final data = value.value;

  if (data == null) {
    if (value.hasError) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: ErrorView(error: value.error!, onRetry: () => ref.invalidate(provider)),
          ),
        ),
      ];
    }
    return [const ProductGridSkeleton()];
  }

  if (data.items.isEmpty) {
    final searchQ = (query.q ?? '').trim();
    return [
      SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: EmptyState(
            icon: LucideIcons.searchX,
            title: context.t('catalog.emptyTitle'),
            text: searchQ.isNotEmpty ? context.t('catalog.emptySearch', {'q': searchQ}) : context.t('catalog.emptyText'),
            actions: [
              AppButton(
                label: context.t('catalog.sendList'),
                icon: LucideIcons.notebookPen,
                onPressed: onSendList ?? () => context.go(searchQ.isNotEmpty ? AppRoutes.blankAdd(searchQ) : AppRoutes.blank),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  final pager = ref.read(provider.notifier);
  return [
    SliverPadding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.page, 0, AppSpacing.page, 10),
      sliver: SliverToBoxAdapter(
        child: Text(context.t('catalog.found', {'count': data.total}), style: AppText.text(size: 14, color: AppColors.ink3)),
      ),
    ),
    ProductSliverGrid(products: data.items, onNearEnd: data.hasMore && !data.loadingMore && data.moreError == null ? pager.loadMore : null),
    SliverToBoxAdapter(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 24 + MediaQuery.paddingOf(context).bottom),
        child: Center(
          child: data.loadingMore
              ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
              : data.moreError != null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(context.t('app.shop.loadMoreError'), style: AppText.hint, textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    AppButton(
                      label: context.t('app.common.retry'),
                      icon: LucideIcons.refreshCw,
                      size: AppButtonSize.sm,
                      variant: AppButtonVariant.outline,
                      onPressed: pager.loadMore,
                    ),
                  ],
                )
              : const SizedBox.shrink(),
        ),
      ),
    ),
  ];
}

/// Кнопка корзины для шапок экранов каталога (с апрельковым счётчиком).
class CartActionButton extends ConsumerWidget {
  const CartActionButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(cartCountProvider);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: AppIconButton(
        icon: LucideIcons.shoppingBasket,
        tooltip: count > 0 ? context.t('nav.cartCount', {'count': count}) : context.t('cart.title'),
        badgeCount: count,
        onPressed: () => context.go(AppRoutes.cart),
      ),
    );
  }
}
