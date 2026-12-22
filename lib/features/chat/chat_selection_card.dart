import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/delivery_prefs.dart';
import '../../core/api/session.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/realtime/realtime.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/chat.dart';
import '../../data/models/customer.dart';
import '../../data/models/order.dart';
import '../../data/repositories/lists_repo.dart';
import '../../data/repositories/profile_repo.dart';
import '../../shared/widgets/widgets.dart';
import '../orders/order_widgets.dart';
import '../orders/orders_providers.dart';
import '../selection/selection_item_card.dart';
import '../selection/selection_screen.dart' show defaultSelectionAddressId, mergeSelection, validateCheckout;
import 'chat_controller.dart';
import 'chat_widgets.dart';

/// Интерактивная карточка подборки прямо в переписке (ТЗ v2, часть 2):
/// позиции с фото/ценой/степпером/удалением, варианты брендов (кроме ручных позиций),
/// чек, выбор сохранённого адреса (`addressId`), одобрение в 1 тап БЕЗ SMS и «Изменить» в чат.
class InlineSelectionCard extends ConsumerStatefulWidget {
  const InlineSelectionCard({
    super.key,
    required this.meta,
    this.onEditInChat,
    this.onOpenFull,
    this.onOpenOrder,
  });

  final ChatMeta meta;
  final VoidCallback? onEditInChat;
  final ValueChanged<String>? onOpenFull;
  final ValueChanged<String>? onOpenOrder;

  @override
  ConsumerState<InlineSelectionCard> createState() => _InlineSelectionCardState();
}

class _InlineSelectionCardState extends ConsumerState<InlineSelectionCard> {
  OrderView? _s;
  Object? _error;
  bool _loading = true;
  bool _confirming = false;
  final Set<String> _busy = {};
  List<PriceChange>? _changes;
  String _itemsSig = '';
  int _seq = 0;

  /// ID выбранного сохранённого адреса (если пользователь переключил или подставился по умолчанию).
  String? _selectedAddressId;

  /// Введённый вручную адрес/ориентир/телефон (если сохранённых адресов нет или пользователь нажал «Изменить»).
  bool _useManualAddress = false;
  String _address = '';
  String _landmark = '';
  String _phone = '';

  String get _token => widget.meta.token ?? '';
  ListsRepo get _repo => ref.read(listsRepoProvider);

  @override
  void initState() {
    super.initState();
    _seedDefaults(null);
    _load();
  }

  @override
  void didUpdateWidget(covariant InlineSelectionCard old) {
    super.didUpdateWidget(old);
    if (old.meta.token != widget.meta.token) {
      _s = null;
      _error = null;
      _changes = null;
      _itemsSig = '';
      _selectedAddressId = null;
      _useManualAddress = false;
      _load();
    }
  }

  static String _signatureOf(OrderView? s) =>
      s == null ? '' : s.items.map((i) => '${i.id}:${i.price}:${i.status.api}').join('|');

  List<Address> _savedAddresses(OrderView s, CustomerProfile? profile) {
    if (s.isOwner && s.savedAddresses.isNotEmpty) return s.savedAddresses;
    if (profile != null && profile.addresses.isNotEmpty) return profile.addresses;
    return const [];
  }

  String? _resolvedAddressId(OrderView s, CustomerProfile? profile) {
    if (_useManualAddress) return null;
    final list = _savedAddresses(s, profile);
    if (list.isEmpty) return null;
    if (_selectedAddressId != null && list.any((a) => a.id == _selectedAddressId)) {
      return _selectedAddressId;
    }
    return defaultSelectionAddressId(list, s.address);
  }

  void _seedDefaults(OrderView? s) {
    final profile = ref.read(sessionProvider);
    final prefs = ref.read(deliveryPrefsProvider);

    if (_address.trim().isEmpty) {
      final fromSel = s?.savedAddresses.where((a) => a.isDefault).firstOrNull?.text ?? s?.savedAddresses.firstOrNull?.text;
      final candidate = s?.address ?? fromSel ?? profile?.defaultAddress?.text ?? profile?.addresses.firstOrNull?.text ?? prefs.address;
      if (candidate != null && candidate.trim().isNotEmpty) _address = candidate.trim();
    }
    if (_landmark.trim().isEmpty) {
      final fromSel = s?.savedAddresses.where((a) => a.isDefault).firstOrNull?.landmark ?? s?.savedAddresses.firstOrNull?.landmark;
      final candidate = (s?.landmark ?? '').trim().isNotEmpty
          ? s!.landmark!.trim()
          : (fromSel ?? profile?.defaultAddress?.landmark ?? prefs.landmark);
      if (candidate != null && candidate.trim().isNotEmpty) _landmark = candidate.trim();
    }
    if (!phoneValid(_phone)) {
      final candidate = (s?.phone ?? '').isNotEmpty ? s!.phone! : (profile?.effectivePhone ?? prefs.phone ?? '');
      if (candidate.isNotEmpty) _phone = phoneMask(candidate);
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (_token.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    final seq = ++_seq;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final d = await _repo.selection(_token);
      if (!mounted || seq != _seq) return;
      final sig = _signatureOf(d);
      setState(() {
        if (sig != _itemsSig) {
          _changes = null;
          _itemsSig = sig;
        }
        _s = d;
        _loading = false;
        _error = null;
      });
      _seedDefaults(d);
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _loading = false;
        if (_s == null) _error = e;
      });
    }
  }

  void _apply(OrderView d, {bool replace = false, bool keepChanges = false}) {
    final merged = replace ? d : mergeSelection(d, _s);
    final sig = _signatureOf(merged);
    setState(() {
      if (!keepChanges && sig != _itemsSig) _changes = null;
      _itemsSig = sig;
      _s = merged;
      _error = null;
    });
    _seedDefaults(_s);
  }

  Future<void> _edit(String itemId, Future<OrderView> Function() call) async {
    if (_busy.contains(itemId) || _confirming) return;
    setState(() => _busy.add(itemId));
    _seq++;
    try {
      final d = await call();
      if (!mounted) return;
      _apply(d);
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _busy.remove(itemId));
    }
  }

  Future<void> _openAddressSheet({bool confirmAfter = false}) async {
    final s = _s;
    final profile = ref.read(sessionProvider);
    final savedList = s == null ? const <Address>[] : _savedAddresses(s, profile);
    final activeId = s == null ? null : _resolvedAddressId(s, profile);
    final activeSaved = activeId == null ? null : savedList.where((a) => a.id == activeId).firstOrNull;

    final saved = await showAppBottomSheet<_DeliveryDraft>(
      context,
      title: context.t('app.account.chat.addressSheetTitle'),
      builder: (ctx) => _DeliverySheetBody(
        initialAddress: activeSaved?.text ?? _address,
        initialLandmark: activeSaved?.landmark ?? _landmark,
        initialPhone: _phone.isNotEmpty ? _phone : '+992 ',
        submitLabel: ctx.t(confirmAfter ? 'app.account.chat.addressSheetConfirm' : 'app.account.chat.addressSheetSave'),
      ),
    );
    if (saved == null || !mounted) return;
    setState(() {
      _useManualAddress = true;
      _selectedAddressId = null;
      _address = saved.address;
      _landmark = saved.landmark;
      _phone = saved.phone;
    });
    await ref.read(deliveryPrefsProvider.notifier).save(address: saved.address, landmark: saved.landmark, phone: saved.phone);
    // Тихо сохраняем новый адрес в профиль, если его там ещё нет.
    final curProfile = ref.read(sessionProvider);
    final already = curProfile?.addresses.any((a) => a.text.trim() == saved.address.trim()) ?? false;
    if (!already) {
      unawaited(
        ref
            .read(profileRepoProvider)
            .addAddress(saved.address, landmark: saved.landmark.isEmpty ? null : saved.landmark, isDefault: true)
            .then((_) {}, onError: (_) {}),
      );
    }
    if (confirmAfter && mounted) {
      await _confirmNow();
    }
  }

  Future<void> _approve() async {
    final s = _s;
    if (s == null || _confirming) return;
    _seedDefaults(s);
    final profile = ref.read(sessionProvider);
    final addrId = _resolvedAddressId(s, profile);
    final hasOrderAddress = (s.address ?? '').trim().length >= 3;
    final hasPhone = phoneValid(_phone) || (s.phone ?? '').isNotEmpty || (s.knownPhone ?? '').isNotEmpty || (profile?.hasOrderPhone ?? false);
    final hasAnyAddress = addrId != null || (_useManualAddress ? _address.trim().length >= 5 : (hasOrderAddress || _address.trim().length >= 5));

    if (!hasAnyAddress || !hasPhone) {
      await _openAddressSheet(confirmAfter: true);
      return;
    }
    await _confirmNow();
  }

  Future<void> _confirmNow() async {
    final s = _s;
    if (s == null || _confirming) return;
    FocusScope.of(context).unfocus();
    final profile = ref.read(sessionProvider);
    final addrId = _resolvedAddressId(s, profile);

    setState(() {
      _confirming = true;
      _changes = null;
    });
    _seq++;
    try {
      // ТЗ v2, часть 2: без SMS-кода. Если выбран сохранённый адрес — передаём `addressId`.
      final d = await _repo.confirmSelection(
        _token,
        addressId: addrId,
        address: addrId == null && _address.trim().length >= 5 ? _address.trim() : null,
        landmark: addrId == null && _landmark.trim().isNotEmpty ? _landmark.trim() : null,
        phone: phoneValid(_phone) ? _phone : null,
      );
      if (!mounted) return;
      final pickedSaved = addrId == null ? null : _savedAddresses(s, profile).where((a) => a.id == addrId).firstOrNull;
      await ref.read(deliveryPrefsProvider.notifier).save(
        address: pickedSaved?.text ?? (_address.trim().isNotEmpty ? _address.trim() : null),
        landmark: pickedSaved?.landmark ?? (_landmark.trim().isNotEmpty ? _landmark.trim() : null),
        phone: phoneValid(_phone) ? _phone : null,
      );
      if (!mounted) return;
      showToast(context, context.t('checkout.done'), tone: ToastTone.success);
      ref.invalidate(lastOrderProvider);
      ref.invalidate(chatControllerProvider);
      OrderView? fresh;
      try {
        fresh = await _repo.selection(_token);
      } catch (_) {}
      if (!mounted) return;
      _apply(fresh ?? d, replace: fresh != null);
    } on PricesChangedException catch (e) {
      if (!mounted) return;
      setState(() => _changes = e.changes);
      if (e.order != null) _apply(e.order!, keepChanges: true);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, tone: ToastTone.error);
    } catch (e) {
      if (mounted) showToast(context, errorText(e), tone: ToastTone.error);
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<OrderChangedEvent>>(orderChangedStreamProvider, (_, next) {
      final e = next.value;
      if (e != null && e.id == _s?.id && !_confirming && _busy.isEmpty) _load(silent: true);
    });
    ref.listen<AppLang>(localeProvider, (_, _) => _load(silent: true));

    final s = _s;
    if (s == null) {
      return _FallbackView(
        meta: widget.meta,
        loading: _loading,
        hasError: _error != null,
        onRetry: _load,
        onOpen: widget.onOpenFull,
      );
    }

    if (s.status != OrderStatus.awaitingClient) {
      return _CompletedSelectionView(
        selection: s,
        token: _token,
        onOpenOrder: widget.onOpenOrder,
        onOpenFull: widget.onOpenFull,
      );
    }

    final lang = context.lang.code;
    final profile = ref.watch(sessionProvider);
    final savedAddresses = _savedAddresses(s, profile);
    final activeAddrId = _resolvedAddressId(s, profile);
    final activeSaved = activeAddrId == null ? null : savedAddresses.where((a) => a.id == activeAddrId).firstOrNull;
    final displayAddress = activeSaved?.text ?? (_useManualAddress ? _address : (s.address ?? _address));
    final displayLandmark = activeSaved?.landmark ?? (_useManualAddress ? _landmark : (s.landmark ?? _landmark));
    final waitingTruck = s.needsTruck && s.truckFee == null;
    final canApprove = s.activeItems.isNotEmpty && s.can.confirm && !waitingTruck && !_confirming;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const BrandIcon(LucideIcons.shoppingBasket, size: 18, color: AppColors.lapis),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                context.t('order.title', {'n': s.number}),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.cardTitle,
              ),
            ),
            if (widget.onOpenFull != null && _token.isNotEmpty)
              AppButton(
                label: context.t('app.account.chat.orderDetails'),
                variant: AppButtonVariant.ghost,
                size: AppButtonSize.sm,
                onPressed: () => widget.onOpenFull!(_token),
              ),
          ],
        ),
        if (_changes != null) ...[
          const SizedBox(height: 8),
          _InlineChangesAlert(changes: _changes!, lang: lang),
        ],
        const SizedBox(height: 8),
        if (s.activeItems.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(context.t('app.account.chat.selEmpty'), style: AppText.text(size: 13.5, color: AppColors.ink3)),
          )
        else
          for (var idx = 0; idx < s.activeItems.length; idx++) ...[
            if (idx > 0) const Divider(height: 16),
            _InlineItemRow(
              key: ValueKey('chat-sel-item-${s.activeItems[idx].id}'),
              item: s.activeItems[idx],
              busy: _busy.contains(s.activeItems[idx].id),
              onQuantity: (v) => _edit(s.activeItems[idx].id, () => _repo.setItemQty(_token, s.activeItems[idx].id, v)),
              onRemove: () => _edit(s.activeItems[idx].id, () => _repo.removeItem(_token, s.activeItems[idx].id)),
              onPickVariant: (pid) => _edit(s.activeItems[idx].id, () => _repo.replaceItem(_token, s.activeItems[idx].id, pid)),
            ),
          ],
        if (s.removedItems.isNotEmpty) ...[
          const SizedBox(height: 10),
          _InlineRemovedList(
            items: s.removedItems,
            busyIds: _busy,
            onRestore: (item) => _edit(item.id, () => _repo.restoreItem(_token, item.id)),
          ),
        ],
        if (s.notFound.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            '${context.t('selection.notFound')}: ${s.notFound.map((i) => i.sourceLine ?? i.name ?? '').where((t) => t.isNotEmpty).join(', ')}',
            style: AppText.text(size: 12.5, color: AppColors.ink3, height: 1.35),
          ),
        ],
        const Divider(height: 20),
        TotalsBlock(
          itemsTotal: s.itemsTotal,
          deliveryFee: s.deliveryFee,
          needsTruck: s.needsTruck,
          truckFee: s.truckFee,
          total: s.total,
          totalSize: 19,
          notes: [
            if (s.hasWeighted) ReceiptNote(icon: LucideIcons.scale, text: context.t('order.weightPending'), color: AppColors.amber),
            if (waitingTruck) ReceiptNote(icon: LucideIcons.truck, text: context.t('app.account.chat.waitingTruck'), color: AppColors.amber),
          ],
        ),
        const SizedBox(height: 12),
        _InlineAddressBlock(
          address: displayAddress,
          landmark: displayLandmark,
          savedAddresses: savedAddresses,
          selectedId: activeAddrId,
          onSelectSaved: (a) => setState(() {
            _useManualAddress = false;
            _selectedAddressId = a.id;
            _address = a.text;
            _landmark = a.landmark ?? '';
          }),
          onChange: () => _openAddressSheet(confirmAfter: false),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final scale = MediaQuery.textScalerOf(context).scale(1);
            final approveBtn = AppButton(
              key: const ValueKey('chat-sel-approve'),
              label: context.t('app.account.chat.approve'),
              icon: LucideIcons.check,
              variant: AppButtonVariant.primary,
              size: AppButtonSize.md,
              expand: true,
              loading: _confirming,
              onPressed: canApprove ? _approve : null,
            );
            final editBtn = AppButton(
              key: const ValueKey('chat-sel-edit'),
              label: context.t('app.account.chat.edit'),
              icon: LucideIcons.pencil,
              variant: AppButtonVariant.outline,
              size: AppButtonSize.md,
              expand: true,
              onPressed: _confirming ? null : widget.onEditInChat,
            );
            if (box.maxWidth < 250 * scale) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [approveBtn, const SizedBox(height: 8), editBtn],
              );
            }
            return Row(
              children: [
                Expanded(child: approveBtn),
                const SizedBox(width: 8),
                Expanded(child: editBtn),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _FallbackView extends StatelessWidget {
  const _FallbackView({
    required this.meta,
    required this.loading,
    required this.hasError,
    required this.onRetry,
    this.onOpen,
  });

  final ChatMeta meta;
  final bool loading;
  final bool hasError;
  final VoidCallback onRetry;
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SelectionCard(meta: meta, onOpen: onOpen),
        if (loading) ...[
          const SizedBox(height: 10),
          const LinearProgressIndicator(minHeight: 2, color: AppColors.lapis, backgroundColor: AppColors.lapisSoft),
        ] else if (hasError) ...[
          const SizedBox(height: 8),
          AppButton(
            label: context.t('app.common.retry'),
            icon: LucideIcons.refreshCw,
            variant: AppButtonVariant.outline,
            size: AppButtonSize.sm,
            onPressed: onRetry,
          ),
        ],
      ],
    );
  }
}

/// Подборка уже не ждёт одобрения: одобрена, возвращена оператору на подбор или отменена.
class _CompletedSelectionView extends StatelessWidget {
  const _CompletedSelectionView({
    required this.selection,
    required this.token,
    this.onOpenOrder,
    this.onOpenFull,
  });

  final OrderView selection;
  final String token;
  final ValueChanged<String>? onOpenOrder;
  final ValueChanged<String>? onOpenFull;

  @override
  Widget build(BuildContext context) {
    final s = selection;
    final lang = context.lang.code;
    final cancelled = s.status == OrderStatus.cancelled;
    final picking = s.status.isCollecting;
    final packing = s.status == OrderStatus.confirmed || s.status == OrderStatus.assembling;
    final titleKey = cancelled
        ? 'app.account.chat.selCancelled'
        : (picking ? 'app.account.chat.selPicking' : 'app.account.chat.selApproved');
    final icon = cancelled ? LucideIcons.circleX : (picking ? LucideIcons.clock : LucideIcons.circleCheck);
    final iconColor = cancelled ? AppColors.pomegranate : (picking ? AppColors.amber : AppColors.leaf);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: BrandIcon(icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                context.t(titleKey, {'n': s.number}),
                style: AppText.cardTitle.copyWith(fontSize: 15.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            StatusBadge(status: s.status, listView: true),
            if (!cancelled && s.total > 0)
              Text(
                money(s.total, lang),
                style: tabular(AppText.text(size: 13.5, weight: FontWeight.w600, color: AppColors.ink2)),
              ),
          ],
        ),
        if (packing) ...[
          const SizedBox(height: 4),
          Text(context.t('app.account.chat.selApprovedText'), style: AppText.text(size: 13, color: AppColors.ink3, height: 1.35)),
        ],
        const SizedBox(height: 10),
        if (s.isOwner && onOpenOrder != null)
          AppButton(
            label: context.t('app.account.chat.openOrder'),
            variant: AppButtonVariant.soft,
            size: AppButtonSize.sm,
            trailingIcon: LucideIcons.arrowRight,
            onPressed: () => onOpenOrder!(s.id),
          )
        else if (onOpenFull != null && token.isNotEmpty)
          AppButton(
            label: context.t('app.account.chat.orderDetails'),
            variant: AppButtonVariant.soft,
            size: AppButtonSize.sm,
            trailingIcon: LucideIcons.arrowRight,
            onPressed: () => onOpenFull!(token),
          ),
      ],
    );
  }
}

class _InlineItemRow extends StatelessWidget {
  const _InlineItemRow({
    super.key,
    required this.item,
    required this.busy,
    required this.onQuantity,
    required this.onRemove,
    required this.onPickVariant,
  });

  final OrderItem item;
  final bool busy;
  final ValueChanged<double> onQuantity;
  final VoidCallback onRemove;
  final ValueChanged<String> onPickVariant;

  @override
  Widget build(BuildContext context) {
    final i = item;
    final lang = context.lang.code;
    final unit = unitLabel(i.unit, lang);
    final hasOld = i.oldPrice != null && i.oldPrice! > i.price;

    return AnimatedOpacity(
      duration: AppMotion.fast,
      opacity: busy ? 0.55 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!i.custom && i.variants.length >= 2) ...[
            VariantPicker(variants: i.variants, busy: busy, onPick: onPickVariant),
            const SizedBox(height: 8),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 48, height: 48, child: ImagePlate(url: i.image, padding: 4)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      i.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.text(size: 15, weight: FontWeight.w600, height: 1.25),
                    ),
                    if ((i.sourceLine ?? '').isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        context.t('order.youWrote', {'line': i.sourceLine}),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.text(size: 13, color: AppColors.ink2, height: 1.3),
                      ),
                    ],
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('${money(i.price, lang)} / $unit', style: tabular(AppText.text(size: 12.5, color: AppColors.ink3))),
                        if (hasOld) Text(money(i.oldPrice, lang), style: AppText.oldPrice.copyWith(fontSize: 12)),
                      ],
                    ),
                    if ((i.note ?? '').isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(i.note!, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.text(size: 12.5, color: AppColors.lapis)),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              QuantityStepper(
                value: i.quantity,
                step: i.step,
                min: i.minQty,
                suffix: unit,
                size: StepperSize.sm,
                disabled: busy,
                onChanged: onQuantity,
                onRemove: onRemove,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  money(i.lineTotal, lang),
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tabular(AppText.display(size: 15.5, weight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InlineRemovedList extends StatelessWidget {
  const _InlineRemovedList({required this.items, required this.busyIds, required this.onRestore});

  final List<OrderItem> items;
  final Set<String> busyIds;
  final ValueChanged<OrderItem> onRestore;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 4),
      decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(AppRadii.button)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.t('selection.removed'), style: AppText.text(size: 12, weight: FontWeight.w500, color: AppColors.ink3)),
          for (final i in items)
            Row(
              children: [
                Expanded(
                  child: Text(
                    i.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.text(size: 13.5, color: AppColors.ink3).copyWith(decoration: TextDecoration.lineThrough),
                  ),
                ),
                AppButton(
                  label: context.t('selection.restore'),
                  variant: AppButtonVariant.ghost,
                  size: AppButtonSize.sm,
                  loading: busyIds.contains(i.id),
                  onPressed: busyIds.contains(i.id) ? null : () => onRestore(i),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _InlineAddressBlock extends StatelessWidget {
  const _InlineAddressBlock({
    required this.address,
    required this.landmark,
    required this.savedAddresses,
    required this.selectedId,
    required this.onSelectSaved,
    required this.onChange,
  });

  final String address;
  final String landmark;
  final List<Address> savedAddresses;
  final String? selectedId;
  final ValueChanged<Address> onSelectSaved;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final hasAddress = address.trim().length >= 3;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(AppRadii.button)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: BrandIcon(LucideIcons.mapPin, size: 15, color: AppColors.lapis),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.t('app.account.chat.deliveryTo'), style: AppText.text(size: 12, weight: FontWeight.w600, color: AppColors.ink3)),
                    const SizedBox(height: 2),
                    Text(
                      hasAddress
                          ? (landmark.trim().isNotEmpty ? '${address.trim()} · ${landmark.trim()}' : address.trim())
                          : context.t('checkout.addressHint'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.text(size: 13.5, color: hasAddress ? AppColors.ink : AppColors.ink3, height: 1.35),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              AppButton(
                label: context.t(hasAddress ? 'app.account.chat.blankChange' : 'app.account.chat.addAddress'),
                variant: AppButtonVariant.ghost,
                size: AppButtonSize.sm,
                onPressed: onChange,
              ),
            ],
          ),
          if (savedAddresses.length >= 2) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final a in savedAddresses)
                  _MiniAddressChip(
                    text: a.chipLabel,
                    selected: selectedId == a.id,
                    onTap: () => onSelectSaved(a),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniAddressChip extends StatelessWidget {
  const _MiniAddressChip({required this.text, required this.selected, required this.onTap});

  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.lapis : AppColors.surface,
      shape: StadiumBorder(side: BorderSide(color: selected ? AppColors.lapis : AppColors.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32, maxWidth: 220),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.text(size: 12.5, weight: FontWeight.w500, color: selected ? Colors.white : AppColors.ink2),
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineChangesAlert extends StatelessWidget {
  const _InlineChangesAlert({required this.changes, required this.lang});

  final List<PriceChange> changes;
  final String lang;

  @override
  Widget build(BuildContext context) {
    final style = AppText.text(size: 13, color: AppColors.amber, height: 1.35);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: AppColors.amberSoft, borderRadius: BorderRadius.circular(AppRadii.button)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.t('selection.changedTitle'), style: style.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          for (final c in changes)
            Text(
              c.isUnavailable
                  ? '• ${context.t('selection.changedGone', {'name': c.name})}'
                  : '• ${context.t('selection.changedPrice', {'name': c.name, 'a': money(c.oldPrice ?? 0, lang), 'b': money(c.newPrice ?? 0, lang)})}',
              style: style,
            ),
        ],
      ),
    );
  }
}

class _DeliveryDraft {
  const _DeliveryDraft({required this.address, required this.landmark, required this.phone});

  final String address;
  final String landmark;
  final String phone;
}

class _DeliverySheetBody extends StatefulWidget {
  const _DeliverySheetBody({
    required this.initialAddress,
    required this.initialLandmark,
    required this.initialPhone,
    required this.submitLabel,
  });

  final String initialAddress;
  final String initialLandmark;
  final String initialPhone;
  final String submitLabel;

  @override
  State<_DeliverySheetBody> createState() => _DeliverySheetBodyState();
}

class _DeliverySheetBodyState extends State<_DeliverySheetBody> {
  late final _address = TextEditingController(text: widget.initialAddress);
  late final _landmark = TextEditingController(text: widget.initialLandmark);
  late final _phone = TextEditingController(text: widget.initialPhone);
  Map<String, String> _errors = const {};

  @override
  void dispose() {
    _address.dispose();
    _landmark.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _clear(String k) {
    if (_errors.containsKey(k)) setState(() => _errors = Map.of(_errors)..remove(k));
  }

  void _submit() {
    final e = validateCheckout(
      address: _address.text,
      phone: _phone.text,
      phone2: '',
      errAddress: context.t('checkout.errAddress'),
      errPhone: context.t('checkout.errPhone'),
    );
    if (e.isNotEmpty) {
      setState(() => _errors = e);
      return;
    }
    Navigator.of(context).pop(_DeliveryDraft(address: _address.text.trim(), landmark: _landmark.text.trim(), phone: _phone.text));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          controller: _address,
          label: context.t('checkout.address'),
          hint: context.t('checkout.addressHint'),
          error: _errors['address'],
          multiline: true,
          minLines: 2,
          maxLines: 3,
          maxLength: 300,
          autofillHints: const [AutofillHints.fullStreetAddress],
          onChanged: (_) => _clear('address'),
        ),
        const SizedBox(height: 12),
        AppTextField(
          controller: _landmark,
          label: context.t('checkout.landmark'),
          placeholder: context.t('checkout.landmarkPlaceholder'),
          maxLength: 200,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 12),
        AppTextField(
          controller: _phone,
          label: context.t('checkout.phone'),
          error: _errors['phone'],
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.done,
          inputFormatters: [PhoneInputFormatter()],
          autofillHints: const [AutofillHints.telephoneNumber],
          style: tabular(AppText.input),
          onChanged: (_) => _clear('phone'),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 16),
        AppButton(
          label: widget.submitLabel,
          icon: LucideIcons.check,
          size: AppButtonSize.lg,
          expand: true,
          onPressed: _submit,
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
