import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';

/// Состояние бесконечной ленты товаров.
class PagedProducts {
  const PagedProducts({
    required this.items,
    required this.page,
    required this.pages,
    required this.total,
    this.loadingMore = false,
    this.moreError,
  });

  final List<Product> items;
  final int page;
  final int pages;
  final int total;
  final bool loadingMore;
  final Object? moreError;

  bool get hasMore => page < pages;

  PagedProducts copyWith({List<Product>? items, int? page, int? pages, int? total, bool? loadingMore, Object? moreError}) => PagedProducts(
    items: items ?? this.items,
    page: page ?? this.page,
    pages: pages ?? this.pages,
    total: total ?? this.total,
    loadingMore: loadingMore ?? this.loadingMore,
    moreError: moreError,
  );
}

/// Пагинатор GET /catalog/products: первая страница — загрузка, дальше [loadMore] через `ProductQuery.copyWith(page)`.
class ProductPager extends AsyncNotifier<PagedProducts> {
  ProductPager(this.query);

  /// Базовый запрос (page = 1).
  final ProductQuery query;

  @override
  Future<PagedProducts> build() async {
    ref.watch(localeProvider);
    final first = await ref.read(catalogRepoProvider).products(query.copyWith(page: 1));
    return PagedProducts(items: first.items, page: first.page, pages: first.pages, total: first.total);
  }

  /// Следующая страница (повторные вызовы во время загрузки игнорируются).
  Future<void> loadMore() async {
    final cur = state.value;
    if (cur == null || cur.loadingMore || !cur.hasMore || state.isLoading) return;
    state = AsyncData(cur.copyWith(loadingMore: true));
    try {
      final next = await ref.read(catalogRepoProvider).products(query.copyWith(page: cur.page + 1));
      if (!ref.mounted) return;
      final seen = {for (final p in cur.items) p.id};
      state = AsyncData(
        cur.copyWith(
          items: [...cur.items, ...next.items.where((p) => !seen.contains(p.id))],
          page: next.page,
          pages: next.pages,
          total: next.total,
          loadingMore: false,
        ),
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = AsyncData(cur.copyWith(loadingMore: false, moreError: e));
    }
  }

  /// Потянуть для обновления: заново с первой страницы.
  Future<void> refresh() async {
    ref.invalidateSelf();
    await future.then((_) {}, onError: (Object _) {});
  }
}

/// Лента товаров по запросу (auto-dispose, без авто-повтора — ошибка сразу показывается с кнопкой).
final productPagerProvider = AsyncNotifierProvider.autoDispose.family<ProductPager, PagedProducts, ProductQuery>(
  ProductPager.new,
  retry: (_, _) => null,
);

/// Подсказки поиска (≥ 2 символов).
final suggestProvider = FutureProvider.autoDispose.family<List<ProductLite>, String>((ref, q) {
  ref.watch(localeProvider);
  return ref.read(catalogRepoProvider).suggest(q);
}, retry: (_, _) => null);

/// Сортировки каталога и их подписи.
const catalogSorts = <(String, String)>[
  ('popular', 'catalog.sortPopular'),
  ('price_asc', 'catalog.sortPriceAsc'),
  ('price_desc', 'catalog.sortPriceDesc'),
  ('discount', 'catalog.sortDiscount'),
  ('name', 'catalog.sortName'),
  ('new', 'app.shop.sortNew'),
];

/// Поиск категории в дереве (корень или дочерняя).
({Category node, Category? parent})? findCategory(List<Category> tree, String slug) {
  for (final c in tree) {
    if (c.slug == slug) return (node: c, parent: null);
    for (final ch in c.children) {
      if (ch.slug == slug) return (node: ch, parent: c);
    }
  }
  return null;
}
