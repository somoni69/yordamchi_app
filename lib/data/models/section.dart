import 'json.dart';
import 'product.dart';

/// Тип раздела: товарный (корзина и Подборка) или заявка (форма — этапы 2–3).
enum SectionKind {
  goods('GOODS'),
  request('REQUEST');

  const SectionKind(this.api);
  final String api;

  static SectionKind fromApi(Object? v) => v == 'REQUEST' ? SectionKind.request : SectionKind.goods;
}

/// Раздел верхнего уровня: Раздел → Категория → Товар (`GET /catalog/sections`).
class AppSection {
  const AppSection({
    required this.id,
    required this.slug,
    required this.name,
    this.subtitle,
    this.icon = 'layout-grid',
    required this.kind,
    this.form,
    this.truckDelivery = false,
    this.sortOrder = 0,
  });

  final String id;
  final String slug;
  final String name;
  final String? subtitle;
  final String icon;
  final SectionKind kind;

  /// SERVICE | ADDRESS | null (для kind == REQUEST).
  final String? form;
  final bool truckDelivery;
  final int sortOrder;

  bool get isGoods => kind == SectionKind.goods;

  factory AppSection.fromJson(Json j) => AppSection(
    id: asString(j['id']),
    slug: asString(j['slug']),
    name: asString(j['name']),
    subtitle: asStringOrNull(j['subtitle']),
    icon: asString(j['icon'], 'layout-grid'),
    kind: SectionKind.fromApi(j['kind']),
    form: asStringOrNull(j['form']),
    truckDelivery: asBool(j['truckDelivery']),
    sortOrder: asInt(j['sortOrder']),
  );
}

/// Раздел с деревом корневых категорий (`GET /catalog/sections/:slug`).
class SectionDetail extends AppSection {
  const SectionDetail({
    required super.id,
    required super.slug,
    required super.name,
    super.subtitle,
    super.icon,
    required super.kind,
    super.form,
    super.truckDelivery,
    super.sortOrder,
    this.categories = const [],
  });

  final List<Category> categories;

  factory SectionDetail.fromJson(Json j) => SectionDetail(
    id: asString(j['id']),
    slug: asString(j['slug']),
    name: asString(j['name']),
    subtitle: asStringOrNull(j['subtitle']),
    icon: asString(j['icon'], 'layout-grid'),
    kind: SectionKind.fromApi(j['kind']),
    form: asStringOrNull(j['form']),
    truckDelivery: asBool(j['truckDelivery']),
    sortOrder: asInt(j['sortOrder']),
    categories: asList(j['categories'], Category.fromJson),
  );
}

/// Раздел в товаре (`Product.section`).
class ProductSection {
  const ProductSection({
    required this.id,
    required this.slug,
    required this.name,
    required this.kind,
    this.truckDelivery = false,
  });

  final String id;
  final String slug;
  final String name;
  final SectionKind kind;
  final bool truckDelivery;

  Json toJson() => {'id': id, 'slug': slug, 'name': name, 'kind': kind.api, 'truckDelivery': truckDelivery};

  factory ProductSection.fromJson(Json j) => ProductSection(
    id: asString(j['id']),
    slug: asString(j['slug']),
    name: asString(j['name']),
    kind: SectionKind.fromApi(j['kind']),
    truckDelivery: asBool(j['truckDelivery']),
  );
}

/// Раздел в заказе (`OrderView.sections`).
class OrderSection {
  const OrderSection({
    required this.id,
    required this.slug,
    required this.name,
    this.icon = 'layout-grid',
    this.truckDelivery = false,
  });

  final String id;
  final String slug;
  final String name;
  final String icon;
  final bool truckDelivery;

  factory OrderSection.fromJson(Json j) => OrderSection(
    id: asString(j['id']),
    slug: asString(j['slug']),
    name: asString(j['name']),
    icon: asString(j['icon'], 'layout-grid'),
    truckDelivery: asBool(j['truckDelivery']),
  );
}

/// Группа позиций одного раздела; `section == null` — раздел неизвестен или выключен.
class SectionGroup<T, S> {
  const SectionGroup({required this.section, required this.items});

  final S? section;
  final List<T> items;
}

/// Группирует позиции по разделам в порядке [sections]. Позиции без известного раздела — в конце.
List<SectionGroup<T, S>> groupBySection<T, S>({
  required List<T> items,
  required List<S> sections,
  required String? Function(T item) itemSectionId,
  required String Function(S section) sectionId,
}) {
  final known = {for (final s in sections) sectionId(s): s};
  final groups = <SectionGroup<T, S>>[];
  for (final s in sections) {
    final sid = sectionId(s);
    final matched = [
      for (final i in items)
        if (itemSectionId(i) == sid) i,
    ];
    if (matched.isNotEmpty) groups.add(SectionGroup(section: s, items: matched));
  }
  final rest = [
    for (final i in items)
      if (itemSectionId(i) == null || !known.containsKey(itemSectionId(i))) i,
  ];
  if (rest.isNotEmpty) groups.add(SectionGroup(section: null, items: rest));
  return groups;
}
