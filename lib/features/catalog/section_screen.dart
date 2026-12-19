import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../../data/repositories/catalog_repo.dart';
import '../../data/repositories/places_repo.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import '../requests/address_help_view.dart';
import '../requests/request_form.dart';
import 'catalog_widgets.dart';
import 'product_pager.dart';

/// Страница раздела `/section/:slug`:
/// - `GOODS` — категории-фильтр, поиск внутри раздела, сортировка, сетка товаров;
/// - `REQUEST` (`SERVICE` — форма услуг, `ADDRESS` — помощь с адресом и справочник мест).
class SectionScreen extends ConsumerStatefulWidget {
  const SectionScreen({
    super.key,
    required this.slug,
    this.initialCategory,
    this.initialQuery,
    this.initialSort,
    this.initialKind,
  });

  final String slug;
  final String? initialCategory;
  final String? initialQuery;
  final String? initialSort;
  final String? initialKind;

  @override
  ConsumerState<SectionScreen> createState() => _SectionScreenState();
}

class _SectionScreenState extends ConsumerState<SectionScreen> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  String? _category;
  String _q = '';
  CatalogFilters _filters = const CatalogFilters();

  @override
  void initState() {
    super.initState();
    _applyRoute();
  }

  @override
  void didUpdateWidget(SectionScreen old) {
    super.didUpdateWidget(old);
    if (old.slug != widget.slug ||
        old.initialCategory != widget.initialCategory ||
        old.initialQuery != widget.initialQuery ||
        old.initialSort != widget.initialSort) {
      _applyRoute();
    }
  }

  void _applyRoute() {
    _category = (widget.initialCategory ?? '').trim().isEmpty ? null : widget.initialCategory!.trim();
    _q = widget.initialQuery?.trim() ?? '';
    _search.text = _q;
    final sort = widget.initialSort?.trim();
    _filters = CatalogFilters(sort: (sort != null && sort.isNotEmpty) ? sort : null);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  ProductQuery _queryFor(SectionDetail section) => ProductQuery(
    section: section.slug,
    category: _category,
    q: _q.isEmpty ? null : _q,
    sort: _filters.sort,
    promo: _filters.promo ? true : null,
    inStock: _filters.inStock ? true : null,
  );

  void _submitSearch([String? text]) {
    final next = (text ?? _search.text).trim();
    FocusScope.of(context).unfocus();
    setState(() => _q = next);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _clearSearch() {
    _search.clear();
    setState(() => _q = '');
  }

  Future<void> _refresh(SectionDetail section) async {
    ref.invalidate(sectionProvider(widget.slug));
    if (section.isGoods) {
      await ref.read(productPagerProvider(_queryFor(section)).notifier).refresh();
    } else if (section.form == 'ADDRESS') {
      ref.invalidate(placesMetaProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(sectionProvider(widget.slug));
    final section = value.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(section?.name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [if (section == null || section.isGoods) const CartActionButton()],
      ),
      body: AsyncValueView<SectionDetail>(
        value: value,
        onRetry: () => ref.invalidate(sectionProvider(widget.slug)),
        error: (e) => Center(
          child: e is ApiException && e.isNotFound
              ? EmptyState(
                  icon: LucideIcons.packageX,
                  title: context.t('section.emptyTitle'),
                  text: context.t('section.emptyText'),
                  actions: [
                    AppButton(
                      label: context.t('section.toHome'),
                      size: AppButtonSize.md,
                      onPressed: () => context.go(AppRoutes.home),
                    ),
                  ],
                )
              : ErrorView(error: e, onRetry: () => ref.invalidate(sectionProvider(widget.slug))),
        ),
        data: (s) => s.isGoods
            ? _goodsBody(context, s)
            : (s.form == 'SERVICE'
                  ? _serviceBody(context, s)
                  : (s.form == 'ADDRESS' ? _addressBody(context, s) : _requestSoon(context, s))),
      ),
    );
  }

  Widget _serviceBody(BuildContext context, SectionDetail s) {
    return RefreshIndicator(
      color: AppColors.lapis,
      onRefresh: () => _refresh(s),
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(AppSpacing.page, 14, AppSpacing.page, 32 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionHeader(section: s),
            const SizedBox(height: 16),
            RequestForm(section: s),
          ],
        ),
      ),
    );
  }

  Widget _addressBody(BuildContext context, SectionDetail s) {
    return RefreshIndicator(
      color: AppColors.lapis,
      onRefresh: () => _refresh(s),
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(AppSpacing.page, 14, AppSpacing.page, 32 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionHeader(section: s),
            const SizedBox(height: 16),
            AddressHelpView(sectionSlug: s.slug, initialKind: AddressKind.fromQuery(widget.initialKind)),
          ],
        ),
      ),
    );
  }

  Widget _requestSoon(BuildContext context, SectionDetail s) {
    return RefreshIndicator(
      color: AppColors.lapis,
      onRefresh: () => _refresh(s),
      child: LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(AppSpacing.page, 16, AppSpacing.page, 32 + MediaQuery.paddingOf(context).bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxHeight - 48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SectionHeader(section: s),
                const SizedBox(height: 24),
                EmptyState(
                  icon: LucideIcons.clock,
                  title: context.t('section.soonTitle'),
                  text: context.t('section.soonText'),
                  actions: [
                    AppButton(
                      label: context.t('order.contactOperator'),
                      icon: LucideIcons.messagesSquare,
                      size: AppButtonSize.md,
                      onPressed: () => context.push(AppRoutes.chat()),
                    ),
                    AppButton(
                      label: context.t('section.toHome'),
                      variant: AppButtonVariant.outline,
                      size: AppButtonSize.md,
                      onPressed: () => context.go(AppRoutes.home),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _goodsBody(BuildContext context, SectionDetail s) {
    final cats = s.categories.where((c) => c.isActive && c.productCount > 0).toList();
    final query = _queryFor(s);
    return RefreshIndicator(
      color: AppColors.lapis,
      onRefresh: () => _refresh(s),
      child: CustomScrollView(
        controller: _scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.page, 14, AppSpacing.page, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SectionHeader(section: s),
                  if (s.truckDelivery) ...[
                    const SizedBox(height: 14),
                    InfoBox.amber(icon: LucideIcons.truck, text: context.t('section.truckNote')),
                  ],
                  const SizedBox(height: 14),
                  Semantics(
                    textField: true,
                    label: context.t('section.search'),
                    child: TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: _submitSearch,
                      textInputAction: TextInputAction.search,
                      style: AppText.input,
                      cursorColor: AppColors.lapis,
                      decoration: InputDecoration(
                        hintText: context.t('section.searchPlaceholder', {'name': s.name}),
                        prefixIcon: const Icon(LucideIcons.search, size: 18, color: AppColors.ink3),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: context.t('search.clear'),
                                onPressed: _clearSearch,
                                icon: const Icon(LucideIcons.x, size: 18, color: AppColors.ink3),
                              ),
                        constraints: const BoxConstraints(minHeight: 46),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (cats.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.page, 12, AppSpacing.page, 0),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    CategoryChip(
                      label: context.t('section.all'),
                      selected: _category == null,
                      onTap: () {
                        if (_category == null) return;
                        setState(() => _category = null);
                        if (_scroll.hasClients) _scroll.jumpTo(0);
                      },
                    ),
                    for (final c in cats)
                      CategoryChip(
                        label: c.name,
                        count: c.productCount,
                        selected: _category == c.slug,
                        onTap: () {
                          if (_category == c.slug) return;
                          setState(() => _category = c.slug);
                          if (_scroll.hasClients) _scroll.jumpTo(0);
                        },
                      ),
                  ],
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 14),
              child: FilterBar(
                filters: _filters,
                searching: _q.isNotEmpty,
                onChanged: (f) {
                  setState(() => _filters = f);
                  if (_scroll.hasClients) _scroll.jumpTo(0);
                },
              ),
            ),
          ),
          ...pagedProductSlivers(context, ref, query),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.section});

  final SectionDetail section;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionIconBadge(iconKey: section.icon, size: 48),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(section.name, style: AppText.pageTitle),
              if ((section.subtitle ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(section.subtitle!.trim(), style: AppText.bodySm),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
