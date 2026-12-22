import '../../core/config.dart';
import 'json.dart';
import 'section.dart';

/// Единицы: PCS | KG | L | PACK | BAG | M2 | M3 | TON | M.
class Units {
  Units._();
  static const pcs = 'PCS';
  static const kg = 'KG';
  static const l = 'L';
  static const pack = 'PACK';
  static const bag = 'BAG';
  static const m2 = 'M2';
  static const m3 = 'M3';
  static const ton = 'TON';
  static const m = 'M';

  static const fractional = {m2, m3, ton, m};
}

/// Дробное количество (шаг 0,5): весовой товар или единицы м², м³, т, м.
bool isFractionalQty(bool isWeighted, [String? unit]) => isWeighted || (unit != null && Units.fractional.contains(unit));

/// Шаг/минимум количества для товара.
double qtyStep(bool isWeighted, [String? unit]) => isFractionalQty(isWeighted, unit) ? AppConst.weightedStep : AppConst.pieceStep;
double qtyMin(bool isWeighted, [String? unit]) => isFractionalQty(isWeighted, unit) ? AppConst.weightedMin : AppConst.pieceMin;

class CategoryRef {
  const CategoryRef({required this.id, required this.slug, required this.name});

  final String id;
  final String slug;
  final String name;

  factory CategoryRef.fromJson(Json j) => CategoryRef(id: asString(j['id']), slug: asString(j['slug']), name: asString(j['name']));
}

class ProductImage {
  const ProductImage({required this.id, required this.url, required this.thumbUrl});

  final String id;
  final String url;
  final String? thumbUrl;

  factory ProductImage.fromJson(Json j) =>
      ProductImage(id: asString(j['id']), url: asString(j['url']), thumbUrl: asStringOrNull(j['thumbUrl']));
}

class Breadcrumb {
  const Breadcrumb({required this.slug, required this.name});

  final String slug;
  final String name;

  factory Breadcrumb.fromJson(Json j) => Breadcrumb(slug: asString(j['slug']), name: asString(j['name']));
}

class Product {
  const Product({
    required this.id,
    required this.sku,
    required this.slug,
    required this.name,
    this.nameRu,
    this.nameTg,
    this.brand,
    this.description,
    this.category,
    this.sectionId,
    this.section,
    required this.price,
    this.oldPrice,
    this.discountPercent,
    required this.basePrice,
    required this.unit,
    required this.isWeighted,
    this.needsTruck,
    required this.inStock,
    required this.stock,
    required this.isActive,
    this.image,
    this.thumb,
    this.images = const [],
    this.updatedAt,
    this.descriptionRu,
    this.descriptionTg,
    this.categoryId,
    this.breadcrumbs = const [],
    this.similar = const [],
  });

  final String id;
  final String sku;
  final String slug;
  final String name;
  final String? nameRu;
  final String? nameTg;
  final String? brand;
  final String? description;
  final CategoryRef? category;
  final String? sectionId;
  final ProductSection? section;
  final double price;
  final double? oldPrice;
  final int? discountPercent;
  final double basePrice;
  final String unit;
  final bool isWeighted;

  /// Признак товара «нужна грузовая машина» (из нового API; на старом null → смотрим на раздел).
  final bool? needsTruck;
  final bool inStock;
  final double stock;
  final bool isActive;
  final String? image;
  final String? thumb;
  final List<ProductImage> images;
  final DateTime? updatedAt;

  // Только в GET /catalog/products/{slug}
  final String? descriptionRu;
  final String? descriptionTg;
  final String? categoryId;
  final List<Breadcrumb> breadcrumbs;
  final List<Product> similar;

  double get step => qtyStep(isWeighted, unit);
  double get minQty => qtyMin(isWeighted, unit);
  bool get hasDiscount => oldPrice != null && oldPrice! > price;
  bool get isTruckDelivery => needsTruck ?? (section?.truckDelivery ?? false);

  factory Product.fromJson(Json j) => Product(
    id: asString(j['id']),
    sku: asString(j['sku']),
    slug: asString(j['slug']),
    name: asString(j['name']),
    nameRu: asStringOrNull(j['nameRu']),
    nameTg: asStringOrNull(j['nameTg']),
    brand: asStringOrNull(j['brand']),
    description: asStringOrNull(j['description']),
    category: asMapOrNull(j['category']) == null ? null : CategoryRef.fromJson(asMap(j['category'])),
    sectionId: asStringOrNull(j['sectionId']) ?? asStringOrNull(asMapOrNull(j['section'])?['id']),
    section: asMapOrNull(j['section']) == null ? null : ProductSection.fromJson(asMap(j['section'])),
    price: asDouble(j['price']),
    oldPrice: asDoubleOrNull(j['oldPrice']),
    discountPercent: asIntOrNull(j['discountPercent']),
    basePrice: asDouble(j['basePrice'], asDouble(j['price'])),
    unit: asString(j['unit'], Units.pcs),
    isWeighted: asBool(j['isWeighted']),
    needsTruck: j.containsKey('needsTruck') ? asBool(j['needsTruck']) : null,
    inStock: asBool(j['inStock'], true),
    stock: asDouble(j['stock']),
    isActive: asBool(j['isActive'], true),
    image: asStringOrNull(j['image']),
    thumb: asStringOrNull(j['thumb']),
    images: asList(j['images'], ProductImage.fromJson),
    updatedAt: asDate(j['updatedAt']),
    descriptionRu: asStringOrNull(j['descriptionRu']),
    descriptionTg: asStringOrNull(j['descriptionTg']),
    categoryId: asStringOrNull(j['categoryId']),
    breadcrumbs: asList(j['breadcrumbs'], Breadcrumb.fromJson),
    similar: asList(j['similar'], Product.fromJson),
  );
}

/// Короткая карточка товара: /catalog/suggest и `alternatives` в позиции подборки.
class ProductLite {
  const ProductLite({
    required this.id,
    required this.slug,
    required this.name,
    required this.price,
    this.oldPrice,
    required this.unit,
    this.thumb,
    required this.inStock,
    required this.isWeighted,
  });

  final String id;
  final String slug;
  final String name;
  final double price;
  final double? oldPrice;
  final String unit;
  final String? thumb;
  final bool inStock;
  final bool isWeighted;

  factory ProductLite.fromJson(Json j) => ProductLite(
    id: asString(j['id']),
    slug: asString(j['slug']),
    name: asString(j['name']),
    price: asDouble(j['price']),
    oldPrice: asDoubleOrNull(j['oldPrice']),
    unit: asString(j['unit'], Units.pcs),
    thumb: asStringOrNull(j['thumb']),
    inStock: asBool(j['inStock'], true),
    isWeighted: asBool(j['isWeighted'], asString(j['unit']) == Units.kg),
  );
}

class PriceRange {
  const PriceRange({required this.min, required this.max});

  final double min;
  final double max;

  factory PriceRange.fromJson(Json j) => PriceRange(min: asDouble(j['min']), max: asDouble(j['max']));
}

/// Ответ GET /catalog/products.
class ProductPage {
  const ProductPage({
    required this.items,
    required this.total,
    required this.page,
    required this.limit,
    required this.pages,
    this.priceRange,
  });

  final List<Product> items;
  final int total;
  final int page;
  final int limit;
  final int pages;
  final PriceRange? priceRange;

  bool get hasMore => page < pages;

  factory ProductPage.fromJson(Json j) => ProductPage(
    items: asList(j['items'], Product.fromJson),
    total: asInt(j['total']),
    page: asInt(j['page'], 1),
    limit: asInt(j['limit'], 24),
    pages: asInt(j['pages'], 1),
    priceRange: asMapOrNull(j['priceRange']) == null ? null : PriceRange.fromJson(asMap(j['priceRange'])),
  );
}

/// Параметры GET /catalog/products.
class ProductQuery {
  const ProductQuery({
    this.section,
    this.q,
    this.category,
    this.sort,
    this.promo,
    this.inStock,
    this.minPrice,
    this.maxPrice,
    this.page = 1,
    this.limit = 30,
  });

  /// slug раздела.
  final String? section;
  final String? q;

  /// slug или id категории.
  final String? category;

  /// popular | price_asc | price_desc | name | new | discount
  final String? sort;
  final bool? promo;
  final bool? inStock;
  final double? minPrice;
  final double? maxPrice;
  final int page;
  final int limit;

  ProductQuery copyWith({int? page}) => ProductQuery(
    section: section,
    q: q,
    category: category,
    sort: sort,
    promo: promo,
    inStock: inStock,
    minPrice: minPrice,
    maxPrice: maxPrice,
    page: page ?? this.page,
    limit: limit,
  );

  Map<String, dynamic> toQuery() => {
    if (section != null && section!.isNotEmpty) 'section': section,
    if (q != null && q!.isNotEmpty) 'q': q,
    if (category != null && category!.isNotEmpty) 'category': category,
    if (sort != null && sort!.isNotEmpty) 'sort': sort,
    if (promo == true) 'promo': 'true',
    if (inStock == true) 'inStock': 'true',
    if (minPrice != null) 'minPrice': minPrice,
    if (maxPrice != null) 'maxPrice': maxPrice,
    'page': page,
    'limit': limit,
  };

  @override
  bool operator ==(Object other) =>
      other is ProductQuery &&
      other.section == section &&
      other.q == q &&
      other.category == category &&
      other.sort == sort &&
      other.promo == promo &&
      other.inStock == inStock &&
      other.minPrice == minPrice &&
      other.maxPrice == maxPrice &&
      other.page == page &&
      other.limit == limit;

  @override
  int get hashCode => Object.hash(section, q, category, sort, promo, inStock, minPrice, maxPrice, page, limit);
}

class Category {
  const Category({
    required this.id,
    required this.slug,
    required this.name,
    this.nameRu,
    this.nameTg,
    this.imageUrl,
    this.sectionId,
    required this.sortOrder,
    required this.isActive,
    this.parentId,
    required this.productCount,
    this.children = const [],
  });

  final String id;
  final String slug;
  final String name;
  final String? nameRu;
  final String? nameTg;
  final String? imageUrl;
  final String? sectionId;
  final int sortOrder;
  final bool isActive;
  final String? parentId;
  final int productCount;
  final List<Category> children;

  factory Category.fromJson(Json j) => Category(
    id: asString(j['id']),
    slug: asString(j['slug']),
    name: asString(j['name']),
    nameRu: asStringOrNull(j['nameRu']),
    nameTg: asStringOrNull(j['nameTg']),
    imageUrl: asStringOrNull(j['imageUrl']),
    sectionId: asStringOrNull(j['sectionId']),
    sortOrder: asInt(j['sortOrder']),
    isActive: asBool(j['isActive'], true),
    parentId: asStringOrNull(j['parentId']),
    productCount: asInt(j['productCount']),
    children: asList(j['children'], Category.fromJson),
  );
}

/// Элемент GET /catalog/banners.
/// Новый формат: `{id, imageUrl, imageMobileUrl, link, alt, bg}` (текст нарисован на картинке).
/// Старый формат: `{id, title, subtitle, imageUrl, link, bg}` (поддержан как фоллбек).
class BannerItem {
  const BannerItem({
    required this.id,
    this.title = '',
    this.subtitle,
    this.alt,
    this.imageUrl,
    this.imageMobileUrl,
    this.link,
    this.bg = '#F4EFE4',
  });

  final String id;
  final String title;
  final String? subtitle;
  final String? alt;
  final String? imageUrl;
  final String? imageMobileUrl;
  final String? link;
  final String bg;

  /// Картинка для телефона (3:2), или запасная десктопная.
  String? get displayImage => (imageMobileUrl ?? '').isNotEmpty ? imageMobileUrl : imageUrl;

  /// Текст для озвучки (alt или старый title).
  String get semanticLabel => (alt ?? '').trim().isNotEmpty ? alt!.trim() : title.trim();

  /// В новом формате весь текст на самой картинке (title нет); в старом — рисуем title поверх.
  bool get hasOverlayText => title.trim().isNotEmpty && (imageMobileUrl == null || imageMobileUrl!.isEmpty);

  factory BannerItem.fromJson(Json j) => BannerItem(
    id: asString(j['id']),
    title: asString(j['title']),
    subtitle: asStringOrNull(j['subtitle']),
    alt: asStringOrNull(j['alt']),
    imageUrl: asStringOrNull(j['imageUrl']),
    imageMobileUrl: asStringOrNull(j['imageMobileUrl']),
    link: asStringOrNull(j['link']),
    bg: asString(j['bg'], '#F4EFE4'),
  );
}

/// Элемент GET /catalog/promotions.
class PromoItem {
  const PromoItem({
    required this.id,
    required this.title,
    required this.target,
    required this.discountType,
    required this.discountValue,
    this.endsAt,
    this.product,
    this.category,
  });

  final String id;
  final String title;

  /// PRODUCT | CATEGORY
  final String target;

  /// PERCENT | FIXED
  final String discountType;
  final double discountValue;
  final DateTime? endsAt;
  final Product? product;
  final CategoryRef? category;

  factory PromoItem.fromJson(Json j) => PromoItem(
    id: asString(j['id']),
    title: asString(j['title']),
    target: asString(j['target']),
    discountType: asString(j['discountType']),
    discountValue: asDouble(j['discountValue']),
    endsAt: asDate(j['endsAt']),
    product: asMapOrNull(j['product']) == null ? null : Product.fromJson(asMap(j['product'])),
    category: asMapOrNull(j['category']) == null ? null : CategoryRef.fromJson(asMap(j['category'])),
  );
}

/// Позиция серверной корзины.
class CartLine {
  const CartLine({required this.product, required this.quantity});

  final Product product;
  final double quantity;

  double get lineTotal => product.price * quantity;

  CartLine copyWith({double? quantity}) => CartLine(product: product, quantity: quantity ?? this.quantity);

  factory CartLine.fromJson(Json j) => CartLine(product: Product.fromJson(asMap(j['product'])), quantity: asDouble(j['quantity'], 1));
}

/// `{productId, quantity}` для PUT /cart и POST /orders/cart.
class CartItemInput {
  const CartItemInput({required this.productId, required this.quantity});

  final String productId;
  final double quantity;

  Json toJson() => {'productId': productId, 'quantity': quantity};
}
