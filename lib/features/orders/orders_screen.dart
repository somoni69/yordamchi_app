import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/session.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/order.dart';
import '../../data/repositories/lists_repo.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import 'order_widgets.dart';
import 'orders_providers.dart';
import 'repeat_order.dart';

/// История заказов /orders (вкладка): страницы по 20, бесконечная прокрутка, «Повторить»,
/// обновление по `order:changed` и pull-to-refresh. Гостя ради пустого списка не создаём.
class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  final _scroll = ScrollController();
  final List<OrderListItem> _items = [];
  int _page = 0;
  int _pages = 1;
  bool _loading = false;
  bool _loadingMore = false;
  bool _loaded = false;
  Object? _error;
  Object? _moreError;
  String? _repeating;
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

  /// Перезагрузить с первой страницы.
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
      final p = await ref.read(listsRepoProvider).orders(page: 1);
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

  /// Свежая первая страница поверх показанного списка: прокрутка и подгруженные страницы остаются на месте.
  void _mergeFresh(List<OrderListItem> fresh) {
    if (!_loaded || _loading || fresh.isEmpty) return;
    final ids = fresh.map((o) => o.id).toSet();
    setState(() {
      _error = null;
      _items
        ..removeWhere((o) => ids.contains(o.id))
        ..insertAll(0, fresh);
    });
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore || _moreError != null) return;
    final seq = _seq;
    setState(() => _loadingMore = true);
    try {
      final p = await ref.read(listsRepoProvider).orders(page: _page + 1);
      if (!mounted || seq != _seq) return;
      setState(() {
        final known = _items.map((e) => e.id).toSet();
        _items.addAll(p.items.where((e) => !known.contains(e.id)));
        _page = p.page;
        _pages = p.pages;
      });
    } catch (e) {
      if (mounted && seq == _seq) setState(() => _moreError = e);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _repeat(OrderListItem o) async {
    setState(() => _repeating = o.id);
    await openRepeatInList(context, ref, o.id);
    if (mounted) setState(() => _repeating = null);
  }

  @override
  Widget build(BuildContext context) {
    // Статусы обновляются сами: по событию и раз в полминуты (см. myOrdersProvider).
    ref.listen<AsyncValue<List<OrderListItem>>>(myOrdersProvider, (_, next) {
      if (next is AsyncData<List<OrderListItem>>) _mergeFresh(next.value);
    });
    ref.listen<String?>(sessionProvider.select((p) => p?.id), (prev, next) {
      if (prev != next) _reload();
    });
    ref.listen<AppLang>(localeProvider, (_, _) => _reload());

    final canPop = Navigator.of(context).canPop();
    return Scaffold(
      appBar: canPop
          ? AppBar(title: Text(context.t('app.flow.orders.title')))
          : TabAppBar(title: context.t('app.flow.orders.title')),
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
      return _scrollableCenter(
        EmptyState(
          icon: LucideIcons.notebookPen,
          title: context.t('account.noOrders'),
          text: context.t('account.noOrdersText'),
          actions: [
            AppButton(
              label: context.t('account.sendList'),
              icon: LucideIcons.sendHorizontal,
              size: AppButtonSize.md,
              onPressed: () => context.go(AppRoutes.home),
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
                size: AppButtonSize.sm,
                variant: AppButtonVariant.outline,
                onPressed: () {
                  setState(() => _moreError = null);
                  _loadMore();
                },
              ),
            );
          }
          // Подгрузка при достижении конца (на коротком списке — сразу).
          WidgetsBinding.instance.addPostFrameCallback((_) => _loadMore());
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))),
          );
        }
        final o = _items[i];
        return OrderRow(
          order: o,
          repeating: _repeating == o.id,
          onTap: () => context.go(AppRoutes.order(o.id)),
          onRepeat: _repeating == null ? () => _repeat(o) : null,
        );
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

/// Карточка истории: «Заказ №N» и сумма → статус → «дата · товары» → фото и «Повторить».
class OrderRow extends StatelessWidget {
  const OrderRow({super.key, required this.order, this.onTap, this.onRepeat, this.repeating = false});

  final OrderListItem order;
  final VoidCallback? onTap;
  final VoidCallback? onRepeat;
  final bool repeating;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final lang = context.lang.code;
    final canRepeat = o.canRepeat && !o.status.isActive;
    // Нижняя строка: фото и/или «Повторить»; без неё стрелка стоит справа от статуса.
    final footer = o.preview.isNotEmpty || canRepeat;
    const chevron = Icon(LucideIcons.chevronRight, size: 20, color: AppColors.ink3);
    final radius = BorderRadius.circular(22);
    final subtitle = [dateTime(o.createdAt, lang), o.title.isEmpty && o.voice ? context.t('order.voiceList') : o.title].where((s) => s.isNotEmpty).join(' · ');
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(child: Text(context.t('order.title', {'n': o.number}), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.cardTitle)),
                  if (o.total > 0) ...[
                    const SizedBox(width: 12),
                    Text(money(o.total, lang), style: tabular(AppText.display(size: 18, weight: FontWeight.w600))),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: StatusBadge(status: o.status, listView: true),
                    ),
                  ),
                  if (!footer) chevron,
                ],
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  subtitle,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.text(size: 13.5, color: AppColors.ink3, height: 1.35),
                ),
              ],
              if (footer) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (o.preview.isNotEmpty) OrderPreviewCircles(urls: o.preview),
                    const Spacer(),
                    if (canRepeat)
                      AppButton(
                        label: context.t('order.repeat'),
                        icon: LucideIcons.rotateCcw,
                        variant: AppButtonVariant.outline,
                        size: AppButtonSize.sm,
                        loading: repeating,
                        onPressed: onRepeat,
                      )
                    else
                      chevron,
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
