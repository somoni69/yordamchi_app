import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/place.dart';
import '../../data/repositories/places_repo.dart';
import '../../shared/widgets/widgets.dart';
import '../catalog/catalog_widgets.dart';
import '../orders/order_widgets.dart';
import '../profile/profile_widgets.dart';
import 'map_links.dart';

/// Поиск по справочнику мест («Помощь с адресом»). Показывается, только когда в справочнике есть хотя бы одно место;
/// «Не нашли?» переносит запрос в форму «Как найти место?».
class PlacesSearchSection extends ConsumerStatefulWidget {
  const PlacesSearchSection({super.key, required this.onNotFound});

  final ValueChanged<String> onNotFound;

  @override
  ConsumerState<PlacesSearchSection> createState() => _PlacesSearchSectionState();
}

class _PlacesSearchSectionState extends ConsumerState<PlacesSearchSection> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _q = '';
  String _category = '';
  String _district = '';
  final List<Place> _items = [];
  int _page = 0;
  int _pages = 1;
  bool _loading = false;
  bool _loadingMore = false;
  bool _loaded = false;
  Object? _error;
  int _seq = 0;

  bool get _hasMore => _page < _pages;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      final trimmed = value.trim();
      if (trimmed == _q) return;
      _q = trimmed;
      _load(reset: true);
    });
  }

  Future<void> _load({required bool reset}) async {
    if (!reset && (_loading || _loadingMore || !_hasMore)) return;
    final seq = reset ? ++_seq : _seq;
    setState(() {
      if (reset) {
        _loading = true;
        _error = null;
      } else {
        _loadingMore = true;
      }
    });
    try {
      final page = reset ? 1 : _page + 1;
      final res = await ref.read(placesRepoProvider).list(
        q: _q,
        category: _category,
        district: _district,
        page: page,
        lang: ref.read(localeProvider).code,
      );
      if (!mounted || seq != _seq) return;
      setState(() {
        if (reset) {
          _items
            ..clear()
            ..addAll(res.items);
        } else {
          final seen = {for (final x in _items) x.id};
          _items.addAll(res.items.where((x) => seen.add(x.id)));
        }
        _page = res.page;
        _pages = res.pages;
        _loaded = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      if (reset) {
        setState(() {
          _error = e;
          _loaded = true;
        });
      } else {
        showToast(context, context.t('addr.placesError'), tone: ToastTone.error);
      }
    } finally {
      if (mounted && seq == _seq) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _pickDistrict(List<String> districts) async {
    final chosen = await showAppBottomSheet<String>(
      context,
      title: context.t('addr.district'),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DistrictOption(
            label: ctx.t('addr.allDistricts'),
            selected: _district.isEmpty,
            onTap: () => Navigator.of(ctx).pop(''),
          ),
          for (final d in districts) ...[
            const Divider(height: 1),
            _DistrictOption(
              label: d,
              selected: _district == d,
              onTap: () => Navigator.of(ctx).pop(d),
            ),
          ],
        ],
      ),
    );
    if (chosen == null || chosen == _district || !mounted) return;
    setState(() => _district = chosen);
    _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final metaAsync = ref.watch(placesMetaProvider);
    ref.listen<AppLang>(localeProvider, (_, _) {
      if (_loaded) _load(reset: true);
    });

    final meta = metaAsync.value;
    if (meta == null || meta.isEmpty) return const SizedBox.shrink();

    if (!_loaded && !_loading && _error == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_loaded && !_loading) _load(reset: true);
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 28),
        Text(context.t('addr.placesTitle'), style: AppText.sectionTitle),
        const SizedBox(height: 4),
        Text(context.t('addr.placesHint'), style: AppText.bodySm),
        const SizedBox(height: 12),
        Semantics(
          textField: true,
          label: context.t('addr.placesSearch'),
          child: TextField(
            key: const ValueKey('places-search'),
            controller: _search,
            onChanged: _onSearchChanged,
            textInputAction: TextInputAction.search,
            maxLength: 100,
            buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
            style: AppText.input,
            cursorColor: AppColors.lapis,
            decoration: InputDecoration(
              hintText: context.t('addr.placesSearch'),
              prefixIcon: const Icon(LucideIcons.search, size: 18, color: AppColors.ink3),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: context.t('search.clear'),
                      onPressed: () {
                        _search.clear();
                        _onSearchChanged('');
                      },
                      icon: const Icon(LucideIcons.x, size: 18, color: AppColors.ink3),
                    ),
              constraints: const BoxConstraints(minHeight: 46),
            ),
          ),
        ),
        if (meta.districts.isNotEmpty) ...[
          const SizedBox(height: 10),
          Semantics(
            button: true,
            label: context.t('addr.district'),
            child: Material(
              color: AppColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.input),
                side: BorderSide(color: _district.isNotEmpty ? AppColors.lapis : AppColors.lineStrong),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const ValueKey('places-district-btn'),
                onTap: () => _pickDistrict(meta.districts),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      const BrandIcon(LucideIcons.mapPin, size: 17, color: AppColors.ink3),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _district.isNotEmpty ? _district : context.t('addr.allDistricts'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.text(
                            size: 15,
                            weight: _district.isNotEmpty ? FontWeight.w600 : FontWeight.w400,
                            color: _district.isNotEmpty ? AppColors.lapis : AppColors.ink2,
                          ),
                        ),
                      ),
                      const Icon(LucideIcons.chevronDown, size: 18, color: AppColors.ink3),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
        if (meta.categories.length > 1) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              CategoryChip(
                label: context.t('section.all'),
                selected: _category.isEmpty,
                onTap: () {
                  if (_category.isEmpty) return;
                  setState(() => _category = '');
                  _load(reset: true);
                },
              ),
              for (final c in meta.categories)
                CategoryChip(
                  label: c.name,
                  count: c.count,
                  selected: _category == c.id,
                  onTap: () {
                    setState(() => _category = _category == c.id ? '' : c.id);
                    _load(reset: true);
                  },
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        if (_error != null)
          InfoBox.amber(icon: LucideIcons.triangleAlert, text: context.t('addr.placesError'))
        else if (_loading && _items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))),
          )
        else if (_items.isEmpty)
          Text(context.t('addr.placesEmpty'), style: AppText.bodySm)
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < _items.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _PlaceCard(place: _items[i]),
              ],
            ],
          ),
        if (_hasMore && _items.isNotEmpty) ...[
          const SizedBox(height: 12),
          AppButton(
            label: context.t('account.loadMore'),
            variant: AppButtonVariant.outline,
            size: AppButtonSize.md,
            expand: true,
            loading: _loadingMore,
            onPressed: () => _load(reset: false),
          ),
        ],
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: AppColors.lapisSoft, borderRadius: BorderRadius.circular(AppRadii.card)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.t('addr.notFound'), style: AppText.cardTitle.copyWith(color: AppColors.lapis)),
              const SizedBox(height: 2),
              Text(context.t('addr.notFoundText'), style: AppText.bodySm),
              const SizedBox(height: 12),
              AppButton(
                key: const ValueKey('places-not-found-btn'),
                label: context.t('addr.find'),
                icon: LucideIcons.search,
                size: AppButtonSize.md,
                expand: true,
                onPressed: () => widget.onNotFound(_q.isNotEmpty ? _q : _search.text.trim()),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DistrictOption extends StatelessWidget {
  const _DistrictOption({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: AppText.text(
                  size: 16,
                  weight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? AppColors.lapis : AppColors.ink,
                ),
              ),
            ),
            if (selected) const Icon(LucideIcons.check, size: 18, color: AppColors.lapis),
          ],
        ),
      ),
    );
  }
}

class _PlaceCard extends StatelessWidget {
  const _PlaceCard({required this.place});

  final Place place;

  @override
  Widget build(BuildContext context) {
    final p = place;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(p.name, style: AppText.cardTitle),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: p.categoryLabel,
                  style: AppText.text(size: 13, weight: FontWeight.w600, color: AppColors.lapis),
                ),
                if ((p.district ?? '').trim().isNotEmpty)
                  TextSpan(
                    text: ' · ${p.district!.trim()}',
                    style: AppText.text(size: 13, color: AppColors.ink3),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _PlaceInfoRow(icon: LucideIcons.mapPin, text: p.address),
          if ((p.landmark ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            _PlaceInfoRow(
              icon: LucideIcons.navigation,
              text: context.t('request.landmarkLine', {'v': p.landmark!.trim()}),
              muted: true,
            ),
          ],
          if ((p.hours ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            _PlaceInfoRow(
              icon: LucideIcons.clock,
              text: context.t('addr.hours', {'v': p.hours!.trim()}),
              muted: true,
            ),
          ],
          if ((p.phone ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: AppButton(
                label: p.phone!.trim(),
                icon: LucideIcons.phone,
                variant: AppButtonVariant.soft,
                size: AppButtonSize.sm,
                onPressed: () => StoreLinks.open(context, StoreLinks.phone(p.phone!.trim())),
              ),
            ),
          ],
          if (p.links != null || safeMapUri(p.mapUrl) != null) ...[
            const SizedBox(height: 10),
            MapLinksBar(links: p.links, mapUrl: p.mapUrl, compact: true),
          ],
        ],
      ),
    );
  }
}

class _PlaceInfoRow extends StatelessWidget {
  const _PlaceInfoRow({required this.icon, required this.text, this.muted = false});

  final IconData icon;
  final String text;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: BrandIcon(icon, size: 16, color: AppColors.ink3),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: AppText.text(size: 14.5, color: muted ? AppColors.ink2 : AppColors.ink, height: 1.35),
          ),
        ),
      ],
    );
  }
}
