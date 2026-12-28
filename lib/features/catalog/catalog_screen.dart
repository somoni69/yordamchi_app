import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import 'catalog_widgets.dart';
import 'product_pager.dart';
import 'section_tiles.dart';

/// Клиент ушёл с вкладки «Каталог» (сигнал из `AppShell`): набранный поиск сбрасывается.
class CatalogLeftNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final catalogLeftProvider = NotifierProvider<CatalogLeftNotifier, int>(CatalogLeftNotifier.new);

/// Вкладка «Каталог»: поиск с подсказками, разделы, фильтры/сортировка, бесконечная лента товаров.
class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key, this.initialQuery, this.initialPromo = false, this.initialSort});

  /// Поисковый запрос из маршрута `/catalog?q=`.
  final String? initialQuery;

  /// Фильтр «Со скидкой» из маршрута `/catalog?promo=1`.
  final bool initialPromo;

  /// Начальная сортировка из маршрута `/catalog?sort=new`.
  final String? initialSort;

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  Timer? _debounce;

  /// Отправленный запрос (лента ищет по нему); пусто — весь каталог.
  String _q = '';

  /// Текст для подсказок (после задержки).
  String _suggestQ = '';
  CatalogFilters _filters = const CatalogFilters();

  @override
  void initState() {
    super.initState();
    _applyRoute();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void didUpdateWidget(CatalogScreen old) {
    super.didUpdateWidget(old);
    if (old.initialQuery != widget.initialQuery || old.initialPromo != widget.initialPromo || old.initialSort != widget.initialSort) {
      _applyRoute();
    }
  }

  void _applyRoute() {
    final q = widget.initialQuery?.trim() ?? '';
    final sort = widget.initialSort?.trim();
    _q = q;
    _controller.text = q;
    _suggestQ = '';
    _filters = CatalogFilters(promo: widget.initialPromo, sort: (sort != null && sort.isNotEmpty) ? sort : null);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _suggestQ = text.trim());
    });
    setState(() {}); // кнопка очистки
  }

  void _submit([String? text]) {
    final q = (text ?? _controller.text).trim();
    _debounce?.cancel();
    _focus.unfocus();
    setState(() {
      _q = q;
      _suggestQ = '';
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _clear() {
    _controller.clear();
    _debounce?.cancel();
    setState(() {
      _suggestQ = '';
      _q = '';
    });
  }

  ProductQuery get _query => _filters.toQuery(q: _q.isEmpty ? null : _q);

  Future<void> _refresh() async {
    ref.invalidate(sectionsProvider);
    ref.invalidate(categoriesProvider);
    await ref.read(productPagerProvider(_query).notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(catalogLeftProvider, (_, _) {
      // Результаты по ссылке (`/catalog?q=…`) — это адрес страницы, а не набранное слово: их не трогаем.
      if ((widget.initialQuery ?? '').trim().isEmpty && (_controller.text.isNotEmpty || _q.isNotEmpty)) _clear();
    });
    final showSuggest = _focus.hasFocus && _suggestQ.length >= 2 && _controller.text.trim().length >= 2;

    return Scaffold(
      body: Column(
        children: [
          _SearchHeader(controller: _controller, focusNode: _focus, onChanged: _onChanged, onSubmitted: _submit, onClear: _clear),
          Expanded(
            child: Stack(
              children: [
                RefreshIndicator(
                  onRefresh: _refresh,
                  color: AppColors.lapis,
                  child: CustomScrollView(
                    controller: _scroll,
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      // Заголовок «Каталог» не показываем (вкладка и так подписана) — только
                      // поясняющий заголовок для поиска и акций.
                      if (_q.isNotEmpty || _filters.promo)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                            child: Text(
                              _q.isNotEmpty ? context.t('catalog.searchTitle', {'q': _q}) : context.t('catalog.promoTitle'),
                              style: AppText.pageTitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                      else
                        const SliverToBoxAdapter(child: SizedBox(height: 12)),
                      if (_q.isEmpty && !_filters.promo) ...[
                        const SliverToBoxAdapter(child: CatalogSections()),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(AppSpacing.page, 0, AppSpacing.page, 12),
                            child: AppButton(
                              key: const ValueKey('catalog-easier-list'),
                              label: context.t('home.easierList'),
                              icon: LucideIcons.notebookPen,
                              variant: AppButtonVariant.soft,
                              size: AppButtonSize.lg,
                              expand: true,
                              onPressed: () => context.go(AppRoutes.home),
                            ),
                          ),
                        ),
                      ],
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: FilterBar(
                            filters: _filters,
                            query: _query,
                            searching: _q.isNotEmpty,
                            onChanged: (f) {
                              setState(() => _filters = f);
                              if (_scroll.hasClients) _scroll.jumpTo(0);
                            },
                          ),
                        ),
                      ),
                      ...pagedProductSlivers(
                        context,
                        ref,
                        _query,
                        onSendList: _q.isNotEmpty ? () => context.go(AppRoutes.blankAdd(_q)) : null,
                        onReset: _filters.narrows ? () => setState(() => _filters = CatalogFilters(sort: _filters.sort)) : null,
                      ),
                    ],
                  ),
                ),
                if (showSuggest)
                  Positioned.fill(
                    child: BlockSemantics(
                      child: _SuggestPanel(
                        q: _suggestQ,
                        onAll: () => _submit(_suggestQ),
                        onPick: (p) {
                          _focus.unfocus();
                          context.push(AppRoutes.product(p.slug));
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchHeader extends StatelessWidget {
  const _SearchHeader({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      color: AppColors.paper,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              textField: true,
              label: context.t('search.placeholder'),
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                onChanged: onChanged,
                onSubmitted: onSubmitted,
                textInputAction: TextInputAction.search,
                style: AppText.input,
                cursorColor: AppColors.lapis,
                decoration: InputDecoration(
                  hintText: context.t('search.placeholder'),
                  prefixIcon: const Icon(LucideIcons.search, size: 20, color: AppColors.ink3),
                  suffixIcon: controller.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: context.t('search.clear'),
                          onPressed: onClear,
                          icon: const Icon(LucideIcons.x, size: 18, color: AppColors.ink3),
                        ),
                  constraints: const BoxConstraints(minHeight: 48),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          const CartActionButton(),
        ],
      ),
    );
  }
}

/// Подсказки поиска поверх ленты.
class _SuggestPanel extends ConsumerWidget {
  const _SuggestPanel({required this.q, required this.onAll, required this.onPick});

  final String q;
  final VoidCallback onAll;
  final ValueChanged<ProductLite> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(suggestProvider(q));
    final lang = context.lang.code;
    final items = value.value ?? const <ProductLite>[];

    return Material(
      color: AppColors.paper,
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          if (value.isLoading) const LinearProgressIndicator(minHeight: 2, color: AppColors.lapis, backgroundColor: AppColors.lapisSoft),
          _SuggestRow(
            leading: const Icon(LucideIcons.search, size: 20, color: AppColors.lapis),
            title: context.t('search.all', {'q': q}),
            titleColor: AppColors.lapis,
            onTap: onAll,
          ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          if (value.hasError && items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(errorText(value.error!), style: AppText.hint),
            )
          else if (!value.isLoading && items.isEmpty)
            Padding(
              key: const ValueKey('suggest-empty'),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.t('search.none', {'q': q}), style: AppText.cardTitle.copyWith(fontSize: 15.5)),
                  const SizedBox(height: 4),
                  Text(context.t('search.noneHint'), style: AppText.bodySm),
                  const SizedBox(height: 12),
                  AppButton(
                    label: context.t('search.toList', {'q': q.length > 24 ? '${q.substring(0, 23)}…' : q}),
                    icon: LucideIcons.notebookPen,
                    size: AppButtonSize.md,
                    onPressed: () {
                      FocusScope.of(context).unfocus();
                      context.go(AppRoutes.blankAdd(q));
                    },
                  ),
                ],
              ),
            ),
          for (final p in items)
            _SuggestRow(
              leading: SizedBox(
                width: 44,
                height: 44,
                child: NetImage(
                  url: p.thumb,
                  fit: BoxFit.contain,
                  radius: BorderRadius.circular(AppRadii.thumb),
                  background: AppColors.surface2,
                  placeholderIconSize: 18,
                ),
              ),
              title: p.name,
              subtitle: p.inStock ? null : context.t('product.outOfStock'),
              price: money(p.price, lang),
              priceNote: context.t('product.perUnit', {'unit': unitLabel(p.unit, lang)}),
              dim: !p.inStock,
              onTap: () => onPick(p),
            ),
        ],
      ),
    );
  }
}

class _SuggestRow extends StatelessWidget {
  const _SuggestRow({
    required this.leading,
    required this.title,
    this.subtitle,
    this.price,
    this.priceNote,
    this.titleColor = AppColors.ink,
    this.dim = false,
    required this.onTap,
  });

  final Widget leading;
  final String title;
  final String? subtitle;

  /// Цена справа и подпись под ней («за 1 шт»).
  final String? price;
  final String? priceNote;
  final Color titleColor;
  final bool dim;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Opacity(opacity: dim ? 0.5 : 1, child: leading),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      // название целиком: по обрезанному не понять, какое это молоко
                      title,
                      style: AppText.text(size: 15, weight: FontWeight.w500, color: titleColor, height: 1.3),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tabular(AppText.text(size: 13, color: AppColors.ink3)),
                      ),
                  ],
                ),
              ),
              if (price != null) ...[
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(price!, style: tabular(AppText.text(size: 15, weight: FontWeight.w700, height: 1.3))),
                    if (priceNote != null) Text(priceNote!, style: AppText.text(size: 13, color: AppColors.ink3)),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Основные разделы «Каталога» (Продукты, Стройматериалы, Услуги, Помощь с адресом) — из админки, как в меню сайта.
/// Категории товаров лежат внутри разделов. Разделов нет или они не загрузились — показываем категории ([RootCategories]).
class CatalogSections extends ConsumerWidget {
  const CatalogSections({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(sectionsProvider);
    final sections = value.value;
    if (sections == null && !value.hasError) return const _TilesSkeleton(count: 4, height: 92);
    if (sections == null || sections.isEmpty) return const RootCategories();
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.page, 0, AppSpacing.page, 12),
      child: SectionTiles(sections: sections, compact: true),
    );
  }
}

/// Заглушка плиток на время загрузки.
class _TilesSkeleton extends StatelessWidget {
  const _TilesSkeleton({required this.count, required this.height});

  final int count;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: _TwoColumns(
        children: List.generate(
          count,
          (_) => Container(
            height: height,
            decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(AppRadii.card)),
          ),
        ),
      ),
    );
  }
}

/// Категории одной строкой (запасной вид, когда разделов нет): товары видны без прокрутки. Кнопка рядом с заголовком раскрывает все разделы сеткой
/// в 2 колонки, поэтому листать вбок «на догадку» не нужно.
class RootCategories extends ConsumerStatefulWidget {
  const RootCategories({super.key});

  @override
  ConsumerState<RootCategories> createState() => _RootCategoriesState();
}

/// Столько разделов помещается на экране без строки: сетка сразу раскрыта.
const int _gridCount = 2;

/// Ширина плитки в строке: на 360 px видно две и край третьей.
const double _stripTileWidth = 150;

class _RootCategoriesState extends ConsumerState<RootCategories> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(categoriesProvider);
    final cats = value.value?.where((c) => c.isActive).toList();

    if (cats == null) {
      if (value.hasError) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(
            children: [
              Expanded(child: Text(errorText(value.error!), style: AppText.hint)),
              AppButton(
                label: context.t('app.common.retry'),
                icon: LucideIcons.refreshCw,
                size: AppButtonSize.sm,
                variant: AppButtonVariant.outline,
                onPressed: () => ref.invalidate(categoriesProvider),
              ),
            ],
          ),
        );
      }
      return const _TilesSkeleton(count: 2, height: 56);
    }
    if (cats.isEmpty) return const SizedBox.shrink();

    final collapsible = cats.length > _gridCount;
    final tiles = [for (final c in cats) _CategoryTile(category: c)];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
          child: Row(
            children: [
              Expanded(child: Text(context.t('catalog.allCategories'), style: AppText.sectionTitle)),
              if (collapsible)
                Flexible(
                  child: AppButton(
                    key: const ValueKey('categories-toggle'),
                    label: _expanded
                        ? context.t('app.shop.showLessCategories')
                        : context.t('app.shop.showAllCategories', {'count': cats.length}),
                    trailingIcon: _expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                    variant: AppButtonVariant.ghost,
                    size: AppButtonSize.sm,
                    onPressed: () => setState(() => _expanded = !_expanded),
                  ),
                ),
            ],
          ),
        ),
        if (!collapsible || _expanded)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _TwoColumns(children: tiles),
          )
        else
          SingleChildScrollView(
            key: const ValueKey('categories-strip'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, tile) in tiles.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    SizedBox(width: _stripTileWidth, child: tile),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
      ],
    );
  }
}

/// Две равные колонки с отступом 8; строки по высоте самой высокой плитки.
class _TwoColumns extends StatelessWidget {
  const _TwoColumns({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 8));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: children[i]),
              const SizedBox(width: 8),
              Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox.shrink()),
            ],
          ),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

/// Плитка раздела: маленькая круглая картинка, название (до 2 строк) и число товаров.
class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.category});

  final Category category;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
      onTap: () => context.push(AppRoutes.category(category.slug)),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [Color(0xFFFFFFFF), AppColors.surface2], radius: 0.9),
            ),
            padding: const EdgeInsets.all(5),
            child: category.imageUrl == null
                ? const Icon3D(Art.grid, size: 26)
                : NetImage(url: category.imageUrl, fit: BoxFit.contain, background: Colors.transparent),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  category.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.text(size: 13, weight: FontWeight.w600, height: 1.2),
                ),
                const SizedBox(height: 2),
                Text(
                  context.t('home.productsCount', {'count': category.productCount}),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tabular(AppText.text(size: 11.5, color: AppColors.ink3)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
