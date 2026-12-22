import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/config.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/realtime/realtime.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/order.dart';
import '../../data/models/section.dart';
import '../../data/repositories/lists_repo.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import '../chat/notify_buttons.dart';
import '../profile/profile_widgets.dart';
import 'order_widgets.dart';
import 'orders_providers.dart';

/// Заказ /orders/:id — ожидание подборки, шкала этапов, состав, суммы, действия
/// (зеркало web pages/order/order-page.tsx). Обновляется по `order:changed` и поллингом (15 с / 60 с).
class OrderScreen extends ConsumerStatefulWidget {
  const OrderScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends ConsumerState<OrderScreen> {
  OrderView? _order;
  Object? _error;
  bool _noSession = false;
  bool _cancelling = false;
  bool _repeating = false;
  Timer? _poll;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _noSession = !ref.read(hasSessionProvider);
    if (!_noSession) _load();
  }

  @override
  void didUpdateWidget(covariant OrderScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      _order = null;
      _error = null;
      _load();
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  void _schedulePoll() {
    _poll?.cancel();
    if (!mounted) return;
    final collecting = _order?.status.isCollecting ?? false;
    final seconds = collecting ? AppConst.pollActiveSeconds : AppConst.pollIdleSeconds;
    _poll = Timer(Duration(seconds: seconds), () => _load(silent: true));
  }

  /// [silent] — фоновое обновление: ошибка не заменяет уже показанный заказ.
  Future<void> _load({bool silent = false}) async {
    final seq = ++_seq;
    if (!silent && _error != null) setState(() => _error = null);
    try {
      final o = await ref.read(listsRepoProvider).order(widget.id);
      if (!mounted || seq != _seq) return;
      setState(() {
        _order = o;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      if (_order == null) {
        setState(() => _error = e);
      } else if (!silent) {
        showToast(context, errorText(e), tone: ToastTone.error);
      }
    } finally {
      if (mounted && seq == _seq) _schedulePoll();
    }
  }

  Future<void> _cancel(OrderView o) async {
    final ok = await showConfirmDialog(
      context,
      icon: LucideIcons.circleX,
      title: context.t('order.cancelTitle', {'n': o.number}),
      text: context.t('order.cancelText'),
      confirmLabel: context.t('order.cancelConfirm'),
      cancelLabel: context.t('order.keep'),
    );
    if (!ok || !mounted) return;
    setState(() => _cancelling = true);
    try {
      final d = await ref.read(listsRepoProvider).cancelOrder(o.id, reason: ref.t('app.flow.order.cancelByClient'));
      if (!mounted) return;
      _seq++;
      setState(() => _order = d);
      showToast(context, context.t('order.cancelled'), tone: ToastTone.success);
      ref.invalidate(lastOrderProvider);
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  Future<void> _repeat(OrderView o) async {
    setState(() => _repeating = true);
    try {
      final d = await ref.read(listsRepoProvider).repeatOrder(o.id);
      if (!mounted) return;
      ref.invalidate(lastOrderProvider);
      context.go(AppRoutes.order(d.id));
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _repeating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<OrderChangedEvent>>(orderChangedStreamProvider, (_, next) {
      final e = next.value;
      if (e != null && e.id == widget.id && !_noSession) _load(silent: true);
    });
    ref.listen<AppLang>(localeProvider, (_, _) {
      if (!_noSession) _load(silent: true);
    });
    ref.listen<bool>(hasSessionProvider, (_, has) {
      if (has && _noSession) {
        setState(() => _noSession = false);
        _load();
      }
    });

    final o = _order;
    return Scaffold(
      appBar: AppBar(title: Text(o == null ? context.t('order.pageTitle') : context.t('order.title', {'n': o.number}))),
      body: _body(context, o),
    );
  }

  Widget _body(BuildContext context, OrderView? o) {
    if (_noSession || (o == null && _error is ApiException && _isAccessError(_error! as ApiException))) {
      return _NotFound(id: widget.id);
    }
    if (o == null && _error != null) {
      return Center(
        child: SingleChildScrollView(
          child: ErrorView(error: _error!, onRetry: _load),
        ),
      );
    }
    if (o == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      color: AppColors.lapis,
      onRefresh: () => _load(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(AppSpacing.page, 16, AppSpacing.page, 32 + MediaQuery.paddingOf(context).bottom),
        children: _content(context, o),
      ),
    );
  }

  static bool _isAccessError(ApiException e) => e.status == 401 || e.status == 403 || e.status == 404;

  List<Widget> _content(BuildContext context, OrderView o) {
    const gap = SizedBox(height: 16);
    final showRepeat =
        o.can.repeat && (o.status == OrderStatus.delivered || o.status == OrderStatus.closed || o.status == OrderStatus.cancelled);
    final visibleItems = o.items.where((i) => i.status != ItemStatus.removed).toList();
    final itemGroups = groupBySection<OrderItem, OrderSection>(
      items: visibleItems,
      sections: o.sections,
      itemSectionId: (i) => i.sectionId,
      sectionId: (sec) => sec.id,
    );

    return [
      // Статус слева, дата и время — у правого края; если не помещаются в строку
      // (длинный статус, крупный шрифт), дата переносится вниз, ничего не обрезается.
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 6,
        children: [
          StatusBadge(status: o.status),
          if (o.createdAt != null) Text(dateTime(o.createdAt, context.lang.code), style: tabular(AppText.text(size: 14, color: AppColors.ink3))),
        ],
      ),
      gap,
      if (o.status.isCollecting) ...[CollectingBanner(hasDraftItems: visibleItems.isNotEmpty, answer: o.answer), gap],
      if (!o.status.isFinished) ...[const TelegramNotifyBlock(card: true), gap],
      if (o.status == OrderStatus.awaitingClient) ...[
        SelectionReadyCard(total: o.total, onTap: () => context.push(AppRoutes.selection(o.token))),
        gap,
      ],
      if (o.status == OrderStatus.cancelled)
        _CancelledBox(reason: o.cancelReason)
      else if (o.timeline.isNotEmpty)
        SectionCard(
          title: context.t('order.timeline'),
          child: OrderTimeline(
            steps: o.timeline,
            finished: o.status == OrderStatus.delivered || o.status == OrderStatus.closed,
          ),
        ),
      gap,
      SectionCard(
        title: visibleItems.isEmpty
            ? context.t('order.yourList')
            : (o.status.isCollecting ? context.t('order.itemsSoFar') : context.t('order.items')),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (visibleItems.isNotEmpty)
              if (itemGroups.length > 1)
                for (var gi = 0; gi < itemGroups.length; gi++) ...[
                  if (gi > 0) const SizedBox(height: 14),
                  SectionHeading(
                    iconKey: itemGroups[gi].section?.icon,
                    name: itemGroups[gi].section?.name ?? context.t('order.otherSection'),
                  ),
                  const SizedBox(height: 6),
                  for (var i = 0; i < itemGroups[gi].items.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    _OrderItemRow(item: itemGroups[gi].items[i]),
                  ],
                ]
              else
                for (var i = 0; i < visibleItems.length; i++) ...[if (i > 0) const Divider(height: 1), _OrderItemRow(item: visibleItems[i])]
            else if ((o.listText ?? '').trim().isNotEmpty && !(o.status.isCollecting && o.notFound.isNotEmpty))
              ListTextNote(text: o.listText!.trim()),
            if (o.listPhotos.isNotEmpty) ...[const SizedBox(height: 12), PhotoStrip(urls: o.listPhotos)],
            if ((o.listComment ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                key: const ValueKey('order-list-comment'),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${context.t('order.comment')}: ',
                        style: AppText.text(size: 14.5, weight: FontWeight.w600, color: AppColors.ink),
                      ),
                      TextSpan(text: o.listComment!.trim()),
                    ],
                  ),
                  style: AppText.text(size: 14.5, color: AppColors.ink, height: 1.4),
                ),
              ),
            ],
            if (o.notFound.isNotEmpty && o.status.isCollecting) ...[
              if (visibleItems.isNotEmpty || o.listPhotos.isNotEmpty) const SizedBox(height: 12),
              _PendingLinesBlock(items: o.notFound),
            ] else if (o.notFound.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                '${context.t('order.notFound')}: ${o.notFound.map((i) => i.sourceLine ?? i.name ?? '').where((s) => s.isNotEmpty).join(', ')}',
                style: AppText.text(size: 14, color: AppColors.ink2, height: 1.4),
              ),
            ],
          ],
        ),
      ),
      if (o.total > 0) ...[
        gap,
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TotalsBlock(
                itemsTotal: o.itemsTotal,
                deliveryFee: o.deliveryFee,
                needsTruck: o.needsTruck,
                truckFee: o.truckFee,
                total: o.total,
                notes: [
                  if (o.weightPending) ReceiptNote(icon: LucideIcons.scale, text: context.t('order.weightPending'), color: AppColors.amber),
                  ReceiptNote(
                    icon: LucideIcons.banknote,
                    text: o.paymentMethod != null ? context.t('order.paid.${o.paymentMethod}') : context.t('order.payOnDelivery'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
      if ((o.address ?? '').isNotEmpty) ...[
        gap,
        SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _IconLine(icon: LucideIcons.mapPin, text: o.address!),
              if ((o.landmark ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(left: 27),
                  child: Text(
                    context.t('order.landmark', {'v': o.landmark!.trim()}),
                    style: AppText.bodySm,
                  ),
                ),
              ],
              if ((o.map?.preferred ?? '').isNotEmpty) ...[
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 19),
                    child: AppButton(
                      label: context.t('address.onMap'),
                      icon: LucideIcons.mapPin,
                      variant: AppButtonVariant.ghost,
                      size: AppButtonSize.sm,
                      onPressed: () => StoreLinks.open(context, Uri.tryParse(o.map!.preferred!)),
                    ),
                  ),
                ),
              ],
              if ([o.phone, o.phone2].any((p) => (p ?? '').isNotEmpty)) ...[
                const SizedBox(height: 8),
                _IconLine(
                  icon: LucideIcons.phone,
                  text: [o.phone, o.phone2].where((p) => (p ?? '').isNotEmpty).map((p) => phoneMask(p!)).join(', '),
                  tabularFigures: true,
                ),
              ],
              if ((o.courierName ?? '').isNotEmpty) ...[
                const SizedBox(height: 8),
                _IconLine(icon: LucideIcons.bike, text: context.t('order.courier', {'name': o.courierName})),
                if ((o.courierPhone ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 27),
                      child: AppButton(
                        key: const ValueKey('order-courier-phone'),
                        label: o.courierPhone!.trim(),
                        icon: LucideIcons.phone,
                        variant: AppButtonVariant.soft,
                        size: AppButtonSize.sm,
                        onPressed: () => StoreLinks.open(context, StoreLinks.phone(o.courierPhone!.trim())),
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
      const SizedBox(height: 24),
      AppButton(
        label: context.t('order.contactOperator'),
        icon: LucideIcons.messagesSquare,
        variant: AppButtonVariant.soft,
        size: AppButtonSize.lg,
        expand: true,
        onPressed: () => context.push(AppRoutes.chat(orderId: o.id)),
      ),
      if (showRepeat) ...[
        const SizedBox(height: 10),
        AppButton(
          label: context.t('order.repeat'),
          icon: LucideIcons.rotateCcw,
          variant: AppButtonVariant.outline,
          size: AppButtonSize.lg,
          expand: true,
          loading: _repeating,
          onPressed: () => _repeat(o),
        ),
      ],
      if (o.can.cancel) ...[
        const SizedBox(height: 10),
        AppButton(
          size: AppButtonSize.lg,
          label: context.t('order.cancel'),
          icon: LucideIcons.circleX,
          variant: AppButtonVariant.danger,
          expand: true,
          loading: _cancelling,
          onPressed: () => _cancel(o),
        ),
      ],
    ];
  }
}

/// Лаписный баннер «Подбираем товары» со спиннером.
class CollectingBanner extends StatelessWidget {
  const CollectingBanner({super.key, this.hasDraftItems = false, this.answer});

  /// Есть уже найденные позиции: показываем честное пояснение про предварительный расчёт.
  final bool hasDraftItems;

  /// «Ответим примерно за 15 минут» или когда откроемся (из `OrderView.answer`).
  final String? answer;

  @override
  Widget build(BuildContext context) {
    final answerText = (answer ?? '').trim();
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: AppColors.lapis, borderRadius: BorderRadius.circular(24)),
      child: Row(
        children: [
          const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white)),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.t('order.collecting'), style: AppText.sectionTitle.copyWith(color: Colors.white)),
                if (answerText.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    answerText,
                    key: const ValueKey('order-answer-time'),
                    style: AppText.text(size: 15.5, weight: FontWeight.w600, color: Colors.white, height: 1.35),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  context.t(hasDraftItems ? 'order.draftNote' : 'order.collectingText'),
                  style: AppText.text(size: 15, color: Colors.white.withValues(alpha: 0.9), height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Строки без уверенного товара во время подбора: как написал клиент, без чужого товара и цены.
class _PendingLinesBlock extends StatelessWidget {
  const _PendingLinesBlock({required this.items});

  final List<OrderItem> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('order-pending-lines'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var idx = 0; idx < items.length; idx++) ...[
            if (idx > 0) const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    items[idx].sourceLine ?? items[idx].name ?? '',
                    style: AppText.text(size: 15.5, weight: FontWeight.w600, color: AppColors.ink, height: 1.3),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.amberSoft,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                    child: Text(
                      context.t('order.operatorPicks'),
                      style: AppText.text(size: 13, weight: FontWeight.w600, color: AppColors.amber, height: 1.2),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            context.t('order.pendingHint'),
            style: AppText.text(size: 13.5, color: AppColors.ink2, height: 1.35),
          ),
        ],
      ),
    );
  }
}

/// Апрельковая карточка «Подборка готова — проверьте» → экран подборки.
class SelectionReadyCard extends StatelessWidget {
  const SelectionReadyCard({super.key, required this.total, required this.onTap});

  final double total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(24);
    return Material(
      color: AppColors.apricot,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.t('order.selectionReady'), style: AppText.sectionTitle),
                    const SizedBox(height: 4),
                    Text(
                      context.t('order.selectionReadyText', {'total': money(total, context.lang.code)}),
                      style: AppText.text(size: 15, height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              const Icon(LucideIcons.arrowRight, size: 24, color: AppColors.ink),
            ],
          ),
        ),
      ),
    );
  }
}

class _CancelledBox extends StatelessWidget {
  const _CancelledBox({this.reason});

  final String? reason;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.pomegranateSoft, borderRadius: BorderRadius.circular(AppRadii.card)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: BrandIcon(LucideIcons.circleX, size: 20, color: AppColors.pomegranate),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.t('status.CANCELLED'), style: AppText.cardTitle.copyWith(color: AppColors.pomegranate)),
                if ((reason ?? '').isNotEmpty) Text(reason!, style: AppText.text(size: 14.5, color: AppColors.pomegranate, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderItemRow extends StatelessWidget {
  const _OrderItemRow({required this.item});

  final OrderItem item;

  @override
  Widget build(BuildContext context) {
    final lang = context.lang.code;
    final i = item;
    final q = i.actualQuantity ?? i.quantity;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(14)),
            clipBehavior: Clip.antiAlias,
            padding: const EdgeInsets.all(4),
            child: NetImage(url: i.image, fit: BoxFit.contain, background: AppColors.surface2, placeholderIconSize: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  i.displayName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.text(size: 15.5, weight: FontWeight.w600, height: 1.3),
                ),
                if ((i.sourceLine ?? '').isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    context.t('order.youWrote', {'line': i.sourceLine}),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.text(size: 13.5, color: AppColors.ink2, height: 1.3),
                  ),
                ],
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: '${num3(q)} ${unitLabel(i.unit, lang)} × ${money(i.price, lang)}'),
                      if (i.isWeighted && i.actualQuantity == null) ...[
                        const TextSpan(text: '  '),
                        const WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: BrandIcon(LucideIcons.scale, size: 12, color: AppColors.amber),
                        ),
                        TextSpan(
                          text: ' ${context.t('order.weightLater')}',
                          style: const TextStyle(color: AppColors.amber),
                        ),
                      ],
                    ],
                  ),
                  style: tabular(AppText.text(size: 13.5, color: AppColors.ink3)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(money(i.lineTotal, lang), style: tabular(AppText.text(size: 15, weight: FontWeight.w600))),
        ],
      ),
    );
  }
}

class _IconLine extends StatelessWidget {
  const _IconLine({required this.icon, required this.text, this.tabularFigures = false});

  final IconData icon;
  final String text;
  final bool tabularFigures;

  @override
  Widget build(BuildContext context) {
    final style = AppText.text(size: 15, height: 1.4);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: BrandIcon(icon, size: 17, color: AppColors.ink3),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: tabularFigures ? tabular(style) : style)),
      ],
    );
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound({required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: EmptyState(
          icon: LucideIcons.receiptText,
          title: context.t('order.notFoundTitle'),
          text: context.t('order.notFoundText'),
          actions: [
            AppButton(
              label: context.t('nav.login'),
              size: AppButtonSize.md,
              onPressed: () => context.push(AppRoutes.login(next: AppRoutes.order(id))),
            ),
          ],
        ),
      ),
    );
  }
}
