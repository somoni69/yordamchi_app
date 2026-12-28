import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';
import 'catalog_widgets.dart';
import 'product_pager.dart';

/// Товары раздела /catalog/:slug: подразделы чипами, фильтры, сортировка, бесконечная лента.
class CategoryProductsScreen extends ConsumerStatefulWidget {
  const CategoryProductsScreen({super.key, required this.slug});

  final String slug;

  @override
  ConsumerState<CategoryProductsScreen> createState() => _CategoryProductsScreenState();
}

class _CategoryProductsScreenState extends ConsumerState<CategoryProductsScreen> {
  late String _slug = widget.slug;
  CatalogFilters _filters = const CatalogFilters();
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(CategoryProductsScreen old) {
    super.didUpdateWidget(old);
    if (old.slug != widget.slug) _slug = widget.slug;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  ProductQuery get _query => _filters.toQuery(category: _slug);

  void _select(String slug) {
    if (slug == _slug) return;
    setState(() => _slug = slug);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _refresh() async {
    ref.invalidate(categoriesProvider);
    await ref.read(productPagerProvider(_query).notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final tree = ref.watch(categoriesProvider).value ?? const <Category>[];
    final found = findCategory(tree, _slug);
    final node = found?.node;
    final parent = found?.parent;

    // Чипы: у корня — «Весь раздел» + дочерние; у дочернего — «Весь раздел «родитель»» + соседние.
    final root = parent ?? node;
    // Пустые подкатегории («0 товаров») клиенту не нужны; открытая по ссылке остаётся видна.
    final subs = root?.children.where((c) => c.isActive && (c.productCount > 0 || c.slug == _slug)).toList() ?? const <Category>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(node?.name ?? context.t('catalog.title'), maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: const [CartActionButton()],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        color: AppColors.lapis,
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (root != null && subs.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 14),
                  // Подразделы переносятся на новые строки — всё видно сразу, без горизонтальной прокрутки.
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        CategoryChip(
                          label: parent == null ? context.t('app.shop.allInSection') : context.t('catalog.allIn', {'name': root.name}),
                          count: root.productCount,
                          selected: _slug == root.slug,
                          onTap: () => _select(root.slug),
                        ),
                        for (final c in subs)
                          CategoryChip(label: c.name, count: c.productCount, selected: _slug == c.slug, onTap: () => _select(c.slug)),
                      ],
                    ),
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 12),
                child: FilterBar(
                  filters: _filters,
                  query: _query,
                  onChanged: (f) {
                    setState(() => _filters = f);
                    if (_scroll.hasClients) _scroll.jumpTo(0);
                  },
                ),
              ),
            ),
            ...pagedProductSlivers(context, ref, _query, onReset: _filters.narrows ? () => setState(() => _filters = CatalogFilters(sort: _filters.sort)) : null),
          ],
        ),
      ),
    );
  }
}
