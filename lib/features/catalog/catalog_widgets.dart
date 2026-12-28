import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/format.dart';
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
    tileWidth + MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4).scale(196);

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

/// Фильтры ленты: сортировка, «Со скидкой», «В наличии», цена.
@immutable
class CatalogFilters {
  const CatalogFilters({this.sort, this.promo = false, this.inStock = false, this.minPrice, this.maxPrice});

  /// null — по умолчанию (popular, а при поиске — по совпадению).
  final String? sort;
  final bool promo;
  final bool inStock;
  final double? minPrice;
  final double? maxPrice;

  /// Сколько фильтров включено — цифра на кнопке «Фильтры». Цена «от — до» считается одним.
  int get activeCount => [sort != null, promo, inStock, minPrice != null || maxPrice != null].where((on) => on).length;

  /// Список товаров сужен (сортировка его не меняет).
  bool get narrows => promo || inStock || minPrice != null || maxPrice != null;

  ProductQuery toQuery({String? q, String? category, String? section}) => ProductQuery(
    section: section,
    q: q,
    category: category,
    sort: sort,
    promo: promo ? true : null,
    inStock: inStock ? true : null,
    minPrice: minPrice,
    maxPrice: maxPrice,
  );
}

/// Одна строка над товарами: «Найдено N товаров» и кнопка «Фильтры» (шторка снизу).
/// [searching] — по умолчанию сортировка «по совпадению». По слову ничего не нашли — строки нет: сразу «Отправить список».
class FilterBar extends ConsumerWidget {
  const FilterBar({super.key, required this.filters, required this.query, required this.onChanged, this.searching = false});

  final CatalogFilters filters;

  /// Запрос ленты под строкой — из него берётся число товаров.
  final ProductQuery query;
  final ValueChanged<CatalogFilters> onChanged;
  final bool searching;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = ref.watch(productPagerProvider(query)).value?.total;
    if (searching && total == 0 && !filters.narrows) return const SizedBox.shrink();
    final count = filters.activeCount;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      child: Row(
        children: [
          Expanded(
            child: Text(
              total == null ? '' : context.t('catalog.found', {'count': total}),
              style: AppText.text(size: 14, color: AppColors.ink3),
            ),
          ),
          const SizedBox(width: 12),
          _Pill(
            key: const ValueKey('catalog-filters'),
            icon: LucideIcons.slidersHorizontal,
            label: context.t('catalog.filters'),
            badge: count,
            onTap: () async {
              final next = await showFilterSheet(context, filters: filters, searching: searching);
              if (next != null) onChanged(next);
            },
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.label, required this.onTap, this.icon, this.selected = false, this.badge = 0});

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool selected;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : AppColors.ink2;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.lapis : AppColors.surface,
        shape: StadiumBorder(side: selected ? BorderSide.none : const BorderSide(color: AppColors.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[Icon(icon, size: 16, color: fg), const SizedBox(width: 6)],
                  Flexible(
                    child: Text(
                      label,
                      style: AppText.text(size: 14, weight: FontWeight.w600, color: fg),
                    ),
                  ),
                  if (badge > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(color: AppColors.lapis, shape: BoxShape.circle),
                      child: Text(
                        '$badge',
                        style: tabular(AppText.text(size: 12, weight: FontWeight.w700, color: Colors.white, height: 1)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Цена из поля: «12,5» и «12.5» — это 12.5; не число — фильтра нет.
double? parsePrice(String raw) {
  final v = double.tryParse(raw.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'));
  return v == null || !v.isFinite || v < 0 ? null : v;
}

/// Шторка «Фильтры»: сортировка, какие товары, цена. Возвращает новый набор или null (закрыли).
Future<CatalogFilters?> showFilterSheet(BuildContext context, {required CatalogFilters filters, bool searching = false}) {
  return showAppBottomSheet<CatalogFilters>(
    context,
    title: context.t('catalog.filters'),
    builder: (_) => _FilterSheetBody(initial: filters, searching: searching),
  );
}

class _FilterSheetBody extends StatefulWidget {
  const _FilterSheetBody({required this.initial, required this.searching});

  final CatalogFilters initial;
  final bool searching;

  @override
  State<_FilterSheetBody> createState() => _FilterSheetBodyState();
}

class _FilterSheetBodyState extends State<_FilterSheetBody> {
  static String _priceText(double? v) => v == null ? '' : num3(v);

  late final String? _defaultSort = widget.searching ? null : catalogSorts.first.$1;
  late String? _sort = widget.initial.sort ?? _defaultSort;
  late bool _promo = widget.initial.promo;
  late bool _inStock = widget.initial.inStock;
  late final _min = TextEditingController(text: _priceText(widget.initial.minPrice));
  late final _max = TextEditingController(text: _priceText(widget.initial.maxPrice));

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  void _apply() => Navigator.of(context).pop(
    CatalogFilters(
      sort: _sort == _defaultSort ? null : _sort,
      promo: _promo,
      inStock: _inStock,
      minPrice: parsePrice(_min.text),
      maxPrice: parsePrice(_max.text),
    ),
  );

  Widget _group(String titleKey, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(context.t(titleKey), style: AppText.groupLabel),
      const SizedBox(height: 8),
      child,
      const SizedBox(height: 18),
    ],
  );

  Widget _price(String key, TextEditingController controller) => Expanded(
    child: AppTextField(
      key: ValueKey(key),
      controller: controller,
      placeholder: context.t(key),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: tabular(AppText.input),
      onSubmitted: (_) => _apply(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final sorts = [if (widget.searching) (null, 'catalog.sortRelevance'), ...catalogSorts];
    final apply = AppButton(
      key: const ValueKey('filters-apply'),
      label: context.t('catalog.apply'),
      size: AppButtonSize.lg,
      expand: true,
      onPressed: _apply,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _group(
          'catalog.sort',
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (value, key) in sorts)
                _Pill(label: context.t(key), selected: _sort == value, onTap: () => setState(() => _sort = value)),
            ],
          ),
        ),
        _group(
          'catalog.show',
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Pill(label: context.t('catalog.onlyPromo'), selected: _promo, onTap: () => setState(() => _promo = !_promo)),
              _Pill(label: context.t('catalog.onlyInStock'), selected: _inStock, onTap: () => setState(() => _inStock = !_inStock)),
            ],
          ),
        ),
        _group(
          'catalog.price',
          Row(
            children: [
              _price('catalog.priceFrom', _min),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('—', style: TextStyle(color: AppColors.ink3)),
              ),
              _price('catalog.priceTo', _max),
            ],
          ),
        ),
        apply,
        if (widget.initial.activeCount > 0) ...[
          const SizedBox(height: 10),
          AppButton(
            key: const ValueKey('filters-reset'),
            label: context.t('catalog.reset'),
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.lg,
            expand: true,
            onPressed: () => Navigator.of(context).pop(const CatalogFilters()),
          ),
        ],
      ],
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
/// [onReset] — включены фильтры: пустота из-за них говорит про фильтры и даёт «Сбросить».
List<Widget> pagedProductSlivers(BuildContext context, WidgetRef ref, ProductQuery query, {VoidCallback? onSendList, VoidCallback? onReset}) {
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
    // Товары есть, но их спрятал фильтр: говорим именно об этом и показываем, как их вернуть.
    final hidden = onReset == null
        ? 0
        : ref.watch(productPagerProvider(ProductQuery(section: query.section, q: query.q, category: query.category, sort: query.sort))).value?.total ?? 0;
    final filtered = onReset != null && (searchQ.isEmpty || hidden > 0);
    final byPrice = query.minPrice != null || query.maxPrice != null;
    final reason = [query.promo ?? false, query.inStock ?? false, byPrice].where((on) => on).length > 1
        ? 'noneFiltered'
        : (query.promo ?? false) ? 'nonePromo' : ((query.inStock ?? false) ? 'noneInStock' : 'nonePrice');
    final send = AppButton(
      label: context.t('catalog.sendList'),
      icon: LucideIcons.notebookPen,
      variant: hidden > 0 ? AppButtonVariant.outline : AppButtonVariant.primary,
      onPressed: onSendList ?? () => context.go(searchQ.isNotEmpty ? AppRoutes.blankAdd(searchQ) : AppRoutes.home),
    );
    return [
      SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: EmptyState(
            icon: LucideIcons.searchX,
            title: hidden > 0 && searchQ.isNotEmpty ? context.t('catalog.$reason', {'q': searchQ}) : context.t('catalog.emptyTitle'),
            text: searchQ.isEmpty
                ? context.t(filtered ? 'catalog.emptyFiltered' : 'catalog.emptyText')
                : (hidden > 0 ? context.t('catalog.noneText') : context.t('catalog.emptySearch', {'q': searchQ})),
            actions: [
              if (hidden > 0)
                AppButton(key: const ValueKey('empty-show-all'), label: context.t('catalog.showAll', {'count': hidden}), onPressed: onReset),
              send,
              if (filtered && hidden == 0)
                AppButton(
                  key: const ValueKey('empty-reset'),
                  label: context.t('catalog.reset'),
                  variant: AppButtonVariant.outline,
                  onPressed: onReset,
                ),
            ],
          ),
        ),
      ),
    ];
  }

  final pager = ref.read(provider.notifier);
  return [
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
