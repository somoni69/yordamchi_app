import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/session.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/realtime/realtime.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../../data/repositories/catalog_repo.dart';
import '../../data/repositories/requests_repo.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import '../orders/orders_providers.dart';
import 'request_widgets.dart';

/// Список заявок на услуги `/requests`: пагинация, pull-to-refresh, живые обновления по `request:changed`.
class RequestsScreen extends ConsumerStatefulWidget {
  const RequestsScreen({super.key});

  @override
  ConsumerState<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends ConsumerState<RequestsScreen> {
  final _scroll = ScrollController();
  final List<RequestListItem> _items = [];
  int _page = 0;
  int _pages = 1;
  bool _loading = false;
  bool _loadingMore = false;
  bool _loaded = false;
  Object? _error;
  Object? _moreError;
  int _seq = 0;

  bool get _hasMore => _page < _pages;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    if (ref.read(hasSessionProvider)) {
      _reload();
    } else {
      _loaded = true;
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    if (pos.pixels > pos.maxScrollExtent - 400) _loadMore();
  }

  Future<void> _reload() async {
    if (!ref.read(hasSessionProvider)) {
      setState(() {
        _items.clear();
        _page = 0;
        _pages = 1;
        _loaded = true;
        _error = null;
      });
      return;
    }
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
      _moreError = null;
    });
    try {
      final p = await ref.read(requestsRepoProvider).list(page: 1);
      if (!mounted || seq != _seq) return;
      setState(() {
        _items
          ..clear()
          ..addAll(p.items);
        _page = p.page;
        _pages = p.pages;
        _loaded = true;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      if (_items.isEmpty) {
        setState(() => _error = e);
      } else {
        showToast(context, errorText(e), tone: ToastTone.error);
      }
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore || _moreError != null) return;
    final seq = _seq;
    setState(() => _loadingMore = true);
    try {
      final p = await ref.read(requestsRepoProvider).list(page: _page + 1);
      if (!mounted || seq != _seq) return;
      final seen = {for (final x in _items) x.id};
      setState(() {
        _items.addAll(p.items.where((x) => seen.add(x.id)));
        _page = p.page;
        _pages = p.pages;
      });
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _moreError = e);
    } finally {
      if (mounted && seq == _seq) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<RequestChangedEvent>>(requestChangedStreamProvider, (_, next) {
      if (next.value != null) _reload();
    });
    ref.listen<String?>(sessionProvider.select((p) => p?.id), (prev, next) {
      if (prev != next) _reload();
    });
    ref.listen<AppLang>(localeProvider, (_, _) => _reload());

    final canPop = Navigator.of(context).canPop();
    return Scaffold(
      appBar: canPop
          ? AppBar(title: Text(context.t('account.tab.requests')))
          : TabAppBar(title: context.t('account.tab.requests')),
      body: RefreshIndicator(color: AppColors.lapis, onRefresh: _reload, child: _body(context)),
    );
  }

  Widget _body(BuildContext context) {
    if (!_loaded && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _items.isEmpty) {
      return _scrollableCenter(ErrorView(error: _error!, onRetry: _reload));
    }
    if (_items.isEmpty) {
      final sections = ref.watch(sectionsProvider).value ?? const <AppSection>[];
      final services = sections.where((s) => !s.isGoods && s.form == 'SERVICE').firstOrNull;
      return _scrollableCenter(
        EmptyState(
          icon: LucideIcons.wrench,
          title: context.t('account.noRequests'),
          actions: [
            if (services != null)
              AppButton(
                label: context.t('account.toServices'),
                icon: LucideIcons.wrench,
                size: AppButtonSize.md,
                onPressed: () => context.push(AppRoutes.section(services.slug)),
              ),
          ],
        ),
      );
    }
    final footer = _hasMore || _moreError != null;
    return ListView.separated(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(AppSpacing.page, 16, AppSpacing.page, 32 + MediaQuery.paddingOf(context).bottom),
      itemCount: _items.length + (footer ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, i) {
        if (i == _items.length) {
          if (_moreError != null) {
            return Center(
              child: AppButton(
                label: context.t('app.common.retry'),
                icon: LucideIcons.refreshCw,
                variant: AppButtonVariant.outline,
                size: AppButtonSize.sm,
                onPressed: () {
                  setState(() => _moreError = null);
                  _loadMore();
                },
              ),
            );
          }
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))),
          );
        }
        final r = _items[i];
        return _RequestRowCard(item: r, onTap: () => context.push(AppRoutes.request(r.id)));
      },
    );
  }

  Widget _scrollableCenter(Widget child) => LayoutBuilder(
    builder: (context, c) => SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: c.maxHeight),
        child: Center(child: child),
      ),
    ),
  );
}

class _RequestRowCard extends StatelessWidget {
  const _RequestRowCard({required this.item, required this.onTap});

  final RequestListItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final lang = context.lang.code;
    final radius = BorderRadius.circular(AppRadii.card);
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionIconBadge(iconKey: item.section.icon, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(context.t('request.title', {'n': item.number}), style: AppText.cardTitle),
                        RequestStatusBadge(status: item.status, isAddress: item.isAddress),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.isAddress
                          ? ((item.destination ?? '').trim().isNotEmpty
                                ? context.t('addr.toFind', {'v': item.destination!.trim()})
                                : context.t('addr.where'))
                          : (item.category ?? item.section.name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.text(size: 14, weight: FontWeight.w500, color: AppColors.ink2),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (item.createdAt != null) dateTime(item.createdAt, lang),
                        if (item.isAddress && (item.answerAddress ?? '').trim().isNotEmpty)
                          context.t('addr.addressLine', {'v': item.answerAddress!.trim()})
                        else if (!item.isAddress && item.description.trim().isNotEmpty)
                          item.description.trim(),
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.hint,
                    ),
                    if ((item.masterName ?? '').isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          BrandIcon(
                            (item.visitText ?? '').isNotEmpty ? LucideIcons.calendarClock : LucideIcons.userRound,
                            size: 14,
                            color: AppColors.lapis,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              (item.visitText ?? '').isNotEmpty
                                  ? context.t('account.requestVisit', {'name': item.masterName, 'when': item.visitText})
                                  : item.masterName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.text(size: 13.5, weight: FontWeight.w500, color: AppColors.lapis),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Icon(LucideIcons.chevronRight, size: 20, color: AppColors.ink3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
