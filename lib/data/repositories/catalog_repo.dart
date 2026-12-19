import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/i18n/i18n.dart';
import '../models/json.dart';
import '../models/product.dart';
import '../models/section.dart';
import '../models/settings.dart';

/// Публичный каталог (без токена).
class CatalogRepo {
  CatalogRepo(this._api);

  final ApiClient _api;

  Map<String, dynamic> get _lang => {'lang': _api.lang};

  /// GET /catalog/sections — активные разделы по порядку.
  Future<List<AppSection>> sections() async {
    final data = await _api.get('/catalog/sections', query: _lang, anonymous: true);
    return asList(data, AppSection.fromJson);
  }

  /// GET /catalog/sections/{slug} — раздел и его корневые категории.
  Future<SectionDetail> section(String slug) async {
    final data = await _api.get('/catalog/sections/${Uri.encodeComponent(slug)}', query: _lang, anonymous: true);
    return SectionDetail.fromJson(asMap(data));
  }

  /// GET /catalog/categories — дерево (всех разделов или одного [section]).
  Future<List<Category>> categories({String? section}) async {
    final data = await _api.get(
      '/catalog/categories',
      query: {if (section != null && section.isNotEmpty) 'section': section, ..._lang},
      anonymous: true,
    );
    return asList(data, Category.fromJson);
  }

  /// GET /catalog/products.
  Future<ProductPage> products(ProductQuery query) async {
    final data = await _api.get('/catalog/products', query: {...query.toQuery(), ..._lang}, anonymous: true);
    return ProductPage.fromJson(asMap(data));
  }

  /// GET /catalog/products/{slugOrId} — с breadcrumbs и similar. 404 → ApiException.
  Future<Product> product(String slugOrId) async {
    final data = await _api.get('/catalog/products/${Uri.encodeComponent(slugOrId)}', query: _lang, anonymous: true);
    return Product.fromJson(asMap(data));
  }

  /// POST /catalog/products/by-ids — в том же порядке.
  Future<List<Product>> productsByIds(List<String> ids) async {
    if (ids.isEmpty) return const [];
    final data = await _api.post('/catalog/products/by-ids', body: {'ids': ids, 'lang': _api.lang}, anonymous: true);
    return asList(data, Product.fromJson);
  }

  /// GET /catalog/suggest — до 8 подсказок.
  Future<List<ProductLite>> suggest(String q) async {
    final data = await _api.get('/catalog/suggest', query: {'q': q, ..._lang}, anonymous: true);
    return asList(data, ProductLite.fromJson);
  }

  /// GET /catalog/promotions.
  Future<List<PromoItem>> promotions() async {
    final data = await _api.get('/catalog/promotions', query: _lang, anonymous: true);
    return asList(data, PromoItem.fromJson);
  }

  /// GET /catalog/banners — активные баннеры главной.
  Future<List<BannerItem>> banners() async {
    final data = await _api.get('/catalog/banners', query: _lang, anonymous: true);
    return asList(data, BannerItem.fromJson);
  }

  /// GET /pages/{slug}: delivery | contacts | privacy | offer | vacancies.
  Future<InfoPage> page(String slug) async {
    final data = await _api.get('/pages/${Uri.encodeComponent(slug)}', anonymous: true);
    return InfoPage.fromJson(asMap(data));
  }
}

final catalogRepoProvider = Provider<CatalogRepo>((ref) => CatalogRepo(ref.watch(apiClientProvider)));

/// Разделы главной (при 404 со старого API — пустой список).
final sectionsProvider = FutureProvider<List<AppSection>>((ref) async {
  ref.watch(localeProvider);
  try {
    return await ref.watch(catalogRepoProvider).sections();
  } on ApiException catch (e) {
    if (e.isNotFound) return const [];
    rethrow;
  }
}, retry: (_, _) => null);

/// Раздел по slug с деревом категорий.
final sectionProvider = FutureProvider.family<SectionDetail, String>((ref, slug) {
  ref.watch(localeProvider);
  return ref.watch(catalogRepoProvider).section(slug);
}, retry: (_, _) => null);

/// Дерево категорий (перезагружается при смене языка).
final categoriesProvider = FutureProvider<List<Category>>((ref) {
  ref.watch(localeProvider);
  return ref.watch(catalogRepoProvider).categories();
});

/// Акции.
final promotionsProvider = FutureProvider<List<PromoItem>>((ref) {
  ref.watch(localeProvider);
  return ref.watch(catalogRepoProvider).promotions();
});

/// Баннеры главной (если API старый и вернул 404 — тихо отдаём пустой список).
final bannersProvider = FutureProvider<List<BannerItem>>((ref) async {
  ref.watch(localeProvider);
  try {
    return await ref.watch(catalogRepoProvider).banners();
  } on ApiException catch (e) {
    if (e.isNotFound) return const [];
    rethrow;
  }
}, retry: (_, _) => null);

/// Новинки для главной.
final newProductsProvider = FutureProvider<List<Product>>((ref) async {
  ref.watch(localeProvider);
  final page = await ref.watch(catalogRepoProvider).products(const ProductQuery(sort: 'new', inStock: true, limit: 10));
  return page.items;
}, retry: (_, _) => null);

/// Популярные товары для главной.
final popularProductsProvider = FutureProvider<List<Product>>((ref) async {
  ref.watch(localeProvider);
  final page = await ref.watch(catalogRepoProvider).products(const ProductQuery(sort: 'popular', inStock: true, limit: 10));
  return page.items;
}, retry: (_, _) => null);

/// Страница каталога по запросу.
final productsProvider = FutureProvider.family<ProductPage, ProductQuery>((ref, query) {
  ref.watch(localeProvider);
  return ref.watch(catalogRepoProvider).products(query);
});

/// Карточка товара по slug.
final productProvider = FutureProvider.family<Product, String>((ref, slug) {
  ref.watch(localeProvider);
  return ref.watch(catalogRepoProvider).product(slug);
});

/// Инфо-страница (delivery | contacts | privacy | offer | vacancies).
final infoPageProvider = FutureProvider.family<InfoPage, String>((ref, slug) {
  return ref.watch(catalogRepoProvider).page(slug);
});
