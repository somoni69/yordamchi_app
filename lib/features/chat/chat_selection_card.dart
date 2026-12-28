import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/delivery_prefs.dart';
import '../../core/api/session.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/location/location_service.dart';
import '../../core/realtime/live_refresh.dart';
import '../../core/realtime/realtime.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/chat.dart';
import '../../data/models/customer.dart';
import '../../data/models/order.dart';
import '../../data/repositories/lists_repo.dart';
import '../../data/repositories/profile_repo.dart';
import '../../shared/widgets/widgets.dart';
import '../home/contact_draft.dart';
import '../orders/cancel_order.dart';
import '../orders/delivery_time.dart';
import '../orders/order_widgets.dart';
import '../orders/orders_providers.dart';
import '../selection/pending_quantities.dart';
import '../selection/selection_item_card.dart';
import '../selection/selection_screen.dart' show defaultSelectionAddressId, mergeSelection, usableOrderAddress;
import 'chat_controller.dart';
import 'chat_widgets.dart';

/// Интерактивная карточка подборки прямо в переписке (ТЗ v2, часть 2):
/// позиции с фото/ценой/степпером/удалением, варианты брендов (кроме ручных позиций),
/// чек, выбор сохранённого адреса (`addressId`), одобрение в 1 тап БЕЗ SMS и «Изменить» в чат.
class InlineSelectionCard extends ConsumerStatefulWidget {
  const InlineSelectionCard({super.key, required this.meta, this.onOpenFull, this.onOpenOrder, this.agreeOnly = false});

  final ChatMeta meta;
  final ValueChanged<String>? onOpenFull;
  final ValueChanged<String>? onOpenOrder;

  /// Только «Подтвердить заказ №… · сумма» под ответом клиента «да»: сумма и адрес — из живого заказа.
  final bool agreeOnly;

  @override
  ConsumerState<InlineSelectionCard> createState() => _InlineSelectionCardState();
}

/// Куда везти, как выбрано в карточке заказа: кнопка под «да» подтверждает с тем же адресом. По токену заказа.
typedef _ChosenDelivery = ({String? addressId, bool manual, String address, String landmark, GeoPoint? point, String phone});
final _chosenDeliveryProvider = Provider<Map<String, _ChosenDelivery>>((ref) => {});

/// id строки «адрес из заказа», которого нет среди сохранённых.
const String _orderAddressId = '__order__';

class _InlineSelectionCardState extends ConsumerState<InlineSelectionCard> with LiveRefresh {
  OrderView? _s;
  Object? _error;
  bool _loading = true;
  bool _confirming = false;
  final Set<String> _busy = {};
  List<PriceChange>? _changes;
  String _itemsSig = '';
  int _seq = 0;
  late PendingQuantities _qty;
  Object? _shownError;

  /// ID выбранного сохранённого адреса (если пользователь переключил или подставился по умолчанию).
  String? _selectedAddressId;

  /// Введённый вручную адрес/ориентир/телефон (если сохранённых адресов нет или пользователь нажал «Изменить»).
  bool _useManualAddress = false;
  String _address = '';
  String _landmark = '';
  GeoPoint? _point;
  String _phone = '';

  String get _token => widget.meta.token ?? '';
  ListsRepo get _repo => ref.read(listsRepoProvider);

  /// Ничего не правят и не сохраняют: карточку можно перечитать с сервера.
  bool get _idle => !_confirming && _busy.isEmpty && _qty.isEmpty;

  PendingQuantities _quantities() {
    final repo = _repo;
    final token = _token;
    return PendingQuantities(
      send: (id, q) async {
        _seq++;
        final d = await repo.setItemQty(token, id, q);
        if (mounted && token == _token) _apply(d);
      },
      savedOf: (id) => _s?.items.where((i) => i.id == id).firstOrNull?.quantity,
      onChanged: () => setState(() {}),
      onFailed: _failed,
      onRolledBack: () => _load(silent: true),
    );
  }

  /// Одна и та же причина — одна подсказка, даже если следом нажали «Подтвердить».
  void _failed(Object e) {
    if (!mounted || identical(e, _shownError)) return;
    _shownError = e;
    showToast(context, errorText(e), tone: ToastTone.error);
  }

  /// «Проверьте заказ» должен открыться уже с тем количеством, которое видно здесь.
  Future<void> _openFull(String token) async {
    try {
      await _qty.save();
    } catch (e) {
      _failed(e);
    }
    if (mounted) widget.onOpenFull?.call(token);
  }

  @override
  void initState() {
    super.initState();
    _qty = _quantities();
    _seedDefaults(null);
    _load();
  }

  @override
  void dispose() {
    _qty.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant InlineSelectionCard old) {
    super.didUpdateWidget(old);
    if (old.meta.token != widget.meta.token) {
      _qty.dispose();
      _qty = _quantities();
      _s = null;
      _error = null;
      _changes = null;
      _itemsSig = '';
      _selectedAddressId = null;
      _useManualAddress = false;
      _load();
    }
  }

  static String _signatureOf(OrderView? s) => s == null ? '' : s.items.map((i) => '${i.id}:${i.price}:${i.status.api}').join('|');

  List<Address> _savedAddresses(OrderView s, CustomerProfile? profile) {
    final own = s.isOwner ? usableAddresses(s.savedAddresses) : const <Address>[];
    final saved = own.isNotEmpty ? own : usableAddresses(profile?.addresses);
    // Адрес заказа не из сохранённых — он первый в списке и выбран.
    final order = usableOrderAddress(s);
    if (saved.isEmpty || order == null || saved.any((a) => a.text.trim() == order)) return saved;
    return [Address(id: _orderAddressId, text: order, landmark: s.landmark, lat: s.lat, lng: s.lng, isDefault: false), ...saved];
  }

  /// По введённому адресу или адресу заказа курьер приедет (улица, ориентир или точка заказа).
  bool _typedAddressUsable(OrderView s) => isUsablePlace(
    text: _address,
    landmark: _landmark,
    hasPoint: _point != null || s.lat != null && s.lng != null && _address.trim() == (s.address ?? '').trim(),
  );

  String? _resolvedAddressId(OrderView s, CustomerProfile? profile) {
    if (_useManualAddress) return null;
    final list = _savedAddresses(s, profile);
    if (list.isEmpty) return null;
    if (_selectedAddressId != null && list.any((a) => a.id == _selectedAddressId)) {
      return _selectedAddressId;
    }
    return defaultSelectionAddressId(list, usableOrderAddress(s));
  }

  void _seedDefaults(OrderView? s) {
    final profile = ref.read(sessionProvider);
    final prefs = ref.read(deliveryPrefsProvider);

    if (_address.trim().isEmpty) {
      final fromSel = s?.savedAddresses.where((a) => a.isDefault).firstOrNull?.text ?? s?.savedAddresses.firstOrNull?.text;
      final candidate = s?.address ?? fromSel ?? profile?.defaultAddress?.text ?? profile?.addresses.firstOrNull?.text ?? prefs.address;
      if (candidate != null && candidate.trim().isNotEmpty) _address = candidate.trim();
    }
    // Ориентир — от того же адреса: к адресу заказа чужой не подставляем.
    if (_landmark.trim().isEmpty && ((s?.address ?? '').trim().isEmpty || (s?.landmark ?? '').trim().isNotEmpty)) {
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

  /// Карточка не должна отстать от переписки; завершённые заказы уже не меняются.
  @override
  void liveRefresh() {
    if (_s != null && _idle && !_s!.status.isFinished) _load(silent: true);
  }

  Future<void> _cancel(OrderView s) async {
    final d = await cancelOrderWithConfirm(context, ref, id: s.id, number: s.number, token: _token);
    if (d == null || !mounted) return;
    _qty.clear();
    _seq++;
    _apply(d);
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
    try {
      await _qty.save();
      _seq++;
      final d = await call();
      if (!mounted) return;
      _apply(d);
    } catch (e) {
      _failed(e);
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
        initialAddress: AddressDraft(text: activeSaved?.text ?? _address, landmark: activeSaved?.landmark ?? _landmark, point: _point),
        initialPhone: _phone.isNotEmpty ? _phone : '+992 ',
        kept: FormDraft(ref, 'chat.$_token'),
        submitLabel: ctx.t(confirmAfter ? 'app.account.chat.addressSheetConfirm' : 'app.account.chat.addressSheetSave'),
      ),
    );
    if (saved == null || !mounted) return;
    final text = saved.address.resolvedText(context);
    final landmark = saved.address.landmark.trim();
    setState(() {
      _useManualAddress = true;
      _selectedAddressId = null;
      _address = text;
      _landmark = landmark == text ? '' : landmark;
      _point = saved.address.hasPoint ? saved.address.point : null;
      _phone = saved.phone;
    });
    _rememberDelivery();
    await ref.read(deliveryPrefsProvider.notifier).save(address: saved.address.text.trim(), landmark: landmark, phone: saved.phone);
    // Тихо сохраняем новый адрес в профиль, если его там ещё нет.
    final curProfile = ref.read(sessionProvider);
    final already = curProfile?.addresses.any((a) => a.text.trim() == text) ?? false;
    if (!already) {
      unawaited(
        ref
            .read(profileRepoProvider)
            .addAddress(text, landmark: _landmark.isEmpty ? null : _landmark, lat: _point?.lat, lng: _point?.lng, isDefault: true)
            .then((_) {}, onError: (_) {}),
      );
    }
    if (confirmAfter && mounted) {
      await _confirmNow();
    }
  }

  void _rememberDelivery() => ref.read(_chosenDeliveryProvider)[_token] = (
    addressId: _selectedAddressId,
    manual: _useManualAddress,
    address: _address,
    landmark: _landmark,
    point: _point,
    phone: _phone,
  );

  Future<void> _approve() async {
    final s = _s;
    if (s == null || _confirming) return;
    final chosen = widget.agreeOnly ? ref.read(_chosenDeliveryProvider)[_token] : null;
    if (chosen != null) {
      _selectedAddressId = chosen.addressId;
      _useManualAddress = chosen.manual;
      _address = chosen.address;
      _landmark = chosen.landmark;
      _point = chosen.point;
      _phone = chosen.phone;
    }
    _seedDefaults(s);
    final profile = ref.read(sessionProvider);
    final addrId = _resolvedAddressId(s, profile);
    final hasPhone =
        phoneValid(_phone) || (s.phone ?? '').isNotEmpty || (s.knownPhone ?? '').isNotEmpty || (profile?.hasOrderPhone ?? false);
    final hasAnyAddress = addrId != null || (_address.trim().length >= 3 && _typedAddressUsable(s));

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
    // Адрес заказа клиент не менял — оставляем его вместе с точкой на карте.
    final keepOrder = addrId == _orderAddressId || (addrId == null && !_useManualAddress && usableOrderAddress(s) != null);

    setState(() {
      _confirming = true;
      _changes = null;
    });
    _seq++;
    final confirmedHere = ref.read(confirmedHereProvider)..add(s.id);
    var ok = false;
    try {
      // подтверждаем ровно то количество, которое видно на экране
      await _qty.save();
      if (!mounted) return;
      _seq++;
      // ТЗ v2, часть 2: без SMS-кода. Если выбран сохранённый адрес — передаём `addressId`.
      final d = await _repo.confirmSelection(
        _token,
        addressId: keepOrder ? null : addrId,
        address: !keepOrder && addrId == null && _address.trim().length >= 3 ? _address.trim() : null,
        landmark: !keepOrder && addrId == null && _landmark.trim().isNotEmpty ? _landmark.trim() : null,
        lat: !keepOrder && addrId == null ? _point?.lat : null,
        lng: !keepOrder && addrId == null ? _point?.lng : null,
        phone: phoneValid(_phone) ? _phone : null,
      );
      ok = true;
      if (!mounted) return;
      final pickedSaved = addrId == null ? null : _savedAddresses(s, profile).where((a) => a.id == addrId).firstOrNull;
      await ref
          .read(deliveryPrefsProvider.notifier)
          .save(
            address: pickedSaved?.text ?? (_address.trim().isNotEmpty ? _address.trim() : null),
            landmark: pickedSaved?.landmark ?? (_landmark.trim().isNotEmpty ? _landmark.trim() : null),
            phone: phoneValid(_phone) ? _phone : null,
          );
      if (!mounted) return;
      // «Заказ подтверждён» тут же приходит сообщением в этот чат — тост повторял бы его.
      ref.invalidate(myOrdersProvider);
      ref.invalidate(chatControllerProvider);
      // сервер записал адрес в профиль — показываем его сразу и на других экранах
      unawaited(ref.read(profileRepoProvider).me().then((_) {}, onError: (_) {}));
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
    } catch (e) {
      _failed(e);
    } finally {
      if (!ok) confirmedHere.remove(s.id);
      if (mounted) setState(() => _confirming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<OrderChangedEvent>>(orderChangedStreamProvider, (_, next) {
      final e = next.value;
      if (e != null && e.id == _s?.id && _idle) _load(silent: true);
    });
    ref.listen<int>(reconnectProvider, (_, _) {
      if (_idle) _load(silent: true);
    });
    ref.listen<AppLang>(localeProvider, (_, _) => _load(silent: true));

    final s = _s == null ? null : _qty.applyTo(_s!);
    if (widget.agreeOnly && (s == null || s.status != OrderStatus.awaitingClient || !s.can.edit || s.activeItems.isEmpty)) return const SizedBox.shrink();
    if (s == null) {
      return _FallbackView(meta: widget.meta, loading: _loading, hasError: _error != null, onRetry: _load, onOpen: widget.onOpenFull);
    }

    if (s.status != OrderStatus.awaitingClient) {
      return _CompletedSelectionView(selection: s, token: _token, onOpenOrder: widget.onOpenOrder, onOpenFull: widget.onOpenFull);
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
    if (widget.agreeOnly) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_changes != null) ...[_InlineChangesAlert(changes: _changes!, lang: lang), const SizedBox(height: 8)],
            AppButton(
              label: context.t('chat.agreeOrder', {'n': s.number, 'total': money(s.total, lang)}),
              icon: LucideIcons.check,
              size: AppButtonSize.lg,
              expand: true,
              loading: _confirming,
              onPressed: canApprove ? _approve : null,
            ),
          ],
        ),
      );
    }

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
          ],
        ),
        if (_changes != null) ...[const SizedBox(height: 8), _InlineChangesAlert(changes: _changes!, lang: lang)],
        const SizedBox(height: 8),
        if (s.activeItems.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(context.t('selection.empty'), key: const ValueKey('chat-sel-empty'), style: AppText.text(size: 15, height: 1.4)),
          )
        else
          for (var idx = 0; idx < s.activeItems.length; idx++) ...[
            if (idx > 0) const Divider(height: 16),
            _InlineItemRow(
              key: ValueKey('chat-sel-item-${s.activeItems[idx].id}'),
              item: s.activeItems[idx],
              busy: _busy.contains(s.activeItems[idx].id),
              onQuantity: _confirming ? null : (v) => _qty.set(s.activeItems[idx].id, v),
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
        if ((s.listComment ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${context.t('order.request')}: ',
                  style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.ink),
                ),
                TextSpan(text: s.listComment!.trim()),
              ],
            ),
            style: AppText.text(size: 13.5, color: AppColors.ink2, height: 1.4),
          ),
        ],
        if (s.activeItems.isNotEmpty) ...[
          const Divider(height: 20),
          TotalsBlock(
            itemsTotal: s.itemsTotal,
            deliveryFee: s.deliveryFee,
            pickup: s.pickup,
            needsTruck: s.needsTruck,
            truckFee: s.truckFee,
            total: s.total,
            totalSize: 19,
            notes: [
              if (s.hasWeighted) ReceiptNote(icon: LucideIcons.scale, text: context.t('order.weightPending'), color: AppColors.amber),
              if (waitingTruck)
                ReceiptNote(icon: LucideIcons.truck, text: context.t('app.account.chat.waitingTruck'), color: AppColors.amber),
            ],
          ),
          DeliveryTimeView(plan: s.delivery, padding: const EdgeInsets.only(top: 10)),
          const SizedBox(height: 12),
          _InlineAddressBlock(
            address: displayAddress,
            landmark: displayLandmark,
            needsFix: activeAddrId == null && _address.trim().isNotEmpty && !_typedAddressUsable(s),
            savedAddresses: savedAddresses,
            selectedId: activeAddrId,
            onSelectSaved: (a) {
              setState(() {
                _useManualAddress = false;
                _selectedAddressId = a.id;
                _address = a.text;
                _landmark = a.landmark ?? '';
              });
              _rememberDelivery();
            },
            onChange: () => _openAddressSheet(confirmAfter: false),
          ),
        ],
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final scale = MediaQuery.textScalerOf(context).scale(1);
            final approveBtn = s.activeItems.isEmpty
                ? AppButton(
                    key: const ValueKey('chat-sel-cancel'),
                    label: context.t('order.cancel'),
                    icon: LucideIcons.circleX,
                    variant: AppButtonVariant.danger,
                    size: AppButtonSize.md,
                    expand: true,
                    onPressed: () => _cancel(s),
                  )
                : AppButton(
                    key: const ValueKey('chat-sel-approve'),
                    label: context.t('app.account.chat.approve'),
                    icon: LucideIcons.check,
                    variant: AppButtonVariant.primary,
                    size: AppButtonSize.md,
                    expand: true,
                    loading: _confirming,
                    onPressed: canApprove ? _approve : null,
                  );
            // «Проверьте заказ»: там меняют количество, заменяют и убирают товары.
            final editBtn = AppButton(
              key: const ValueKey('chat-sel-edit'),
              label: context.t('app.account.chat.edit'),
              icon: LucideIcons.pencil,
              variant: AppButtonVariant.outline,
              size: AppButtonSize.md,
              expand: true,
              onPressed: _confirming || widget.onOpenFull == null ? null : () => unawaited(_openFull(s.token)),
            );
            if (box.maxWidth < 330 * scale) {
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [approveBtn, const SizedBox(height: 8), editBtn]);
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
  const _FallbackView({required this.meta, required this.loading, required this.hasError, required this.onRetry, this.onOpen});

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

/// Подборка уже не ждёт одобрения: одобрена, возвращена оператору на подбор или отменена. Одна тихая строка со ссылкой:
/// что происходит с заказом, говорят сообщения ниже, второй раз это не пишем.
class _CompletedSelectionView extends StatelessWidget {
  const _CompletedSelectionView({required this.selection, required this.token, this.onOpenOrder, this.onOpenFull});

  final OrderView selection;
  final String token;
  final ValueChanged<String>? onOpenOrder;
  final ValueChanged<String>? onOpenFull;

  @override
  Widget build(BuildContext context) {
    final s = selection;
    final title = switch (s.status) {
      OrderStatus.cancelled => context.t('app.account.chat.selCancelled', {'n': s.number}),
      _ when s.status.isCollecting => context.t('app.account.chat.selPicking', {'n': s.number}),
      _ => [
        context.t('app.account.chat.selApproved', {'n': s.number}),
        if (s.total > 0) money(s.total, context.lang.code),
      ].join(' · '),
    };
    final onTap = s.isOwner && onOpenOrder != null
        ? () => onOpenOrder!(s.id)
        : (onOpenFull != null && token.isNotEmpty ? () => onOpenFull!(token) : null);
    return Semantics(
      button: onTap != null,
      child: InkWell(
        key: const ValueKey('chat-sel-closed'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.button),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              const BrandIcon(LucideIcons.shoppingBasket, size: 18, color: AppColors.ink3),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title, style: tabular(AppText.text(size: 15, color: AppColors.ink2, height: 1.35))),
              ),
              if (onTap != null) const Icon(LucideIcons.chevronRight, size: 20, color: AppColors.ink3),
            ],
          ),
        ),
      ),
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
  final ValueChanged<double>? onQuantity;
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
                      Text(
                        i.note!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.text(size: 12.5, color: AppColors.lapis),
                      ),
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
                disabled: busy || onQuantity == null,
                onChanged: (v) => onQuantity?.call(v),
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
          Text(
            context.t('selection.removed'),
            style: AppText.text(size: 12, weight: FontWeight.w500, color: AppColors.ink3),
          ),
          for (final i in items)
            Row(
              children: [
                Expanded(
                  child: Text(
                    i.displayName,
                    style: AppText.text(size: 13.5, color: AppColors.ink3, height: 1.3).copyWith(decoration: TextDecoration.lineThrough),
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
    this.needsFix = false,
    required this.savedAddresses,
    required this.selectedId,
    required this.onSelectSaved,
    required this.onChange,
  });

  final String address;
  final String landmark;

  /// В адресе только город: просим дописать до одобрения.
  final bool needsFix;
  final List<Address> savedAddresses;
  final String? selectedId;
  final ValueChanged<Address> onSelectSaved;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final hasAddress = address.trim().length >= 3;
    final pickOne = savedAddresses.length >= 2 && selectedId != null;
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
                    Text(
                      context.t('app.account.chat.deliveryTo'),
                      style: AppText.text(size: 12, weight: FontWeight.w600, color: AppColors.ink3),
                    ),
                    // Адресов несколько — каждый виден один раз, в списке ниже.
                    if (!pickOne) ...[
                      const SizedBox(height: 2),
                      Text(
                        hasAddress
                            ? (landmark.trim().isNotEmpty ? '${address.trim()} · ${landmark.trim()}' : address.trim())
                            : context.t('checkout.addressHint'),
                        style: AppText.text(size: 13.5, color: hasAddress ? AppColors.ink : AppColors.ink3, height: 1.35),
                      ),
                    ],
                    if (needsFix) ...[
                      const SizedBox(height: 4),
                      Text(
                        context.t('address.fixVague'),
                        key: const ValueKey('address-note'),
                        style: AppText.text(size: 13, weight: FontWeight.w500, color: AppColors.amber, height: 1.35),
                      ),
                    ],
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
            AddressOptions(options: savedAddresses, selectedId: selectedId, onSelect: onSelectSaved),
          ],
        ],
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
  const _DeliveryDraft({required this.address, required this.phone});

  final AddressDraft address;
  final String phone;
}

class _DeliverySheetBody extends StatefulWidget {
  const _DeliverySheetBody({required this.initialAddress, required this.initialPhone, required this.submitLabel, required this.kept});

  final AddressDraft initialAddress;
  final String initialPhone;
  final String submitLabel;
  final FormDraft<_DeliveryDraft> kept;

  @override
  State<_DeliverySheetBody> createState() => _DeliverySheetBodyState();
}

class _DeliverySheetBodyState extends State<_DeliverySheetBody> {
  late AddressDraft _address = widget.kept.value?.address ?? widget.initialAddress;
  late final _phone = TextEditingController(text: widget.kept.value?.phone ?? widget.initialPhone);
  final _addressFocus = FocusNode();
  String? _addressErr;
  String? _phoneErr;

  @override
  void initState() {
    super.initState();
    // «Указать адрес» — сразу к полю «Адрес», с курсором.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _address.validate(context, requireCustomLabel: false) != null) _addressFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _phone.dispose();
    _addressFocus.dispose();
    super.dispose();
  }

  void _keep() => widget.kept.keep(_DeliveryDraft(address: _address, phone: _phone.text));

  void _submit() {
    final ae = _address.validate(context, requireCustomLabel: false);
    final pe = phoneError(context, _phone.text);
    if (ae != null || pe != null) {
      setState(() {
        _addressErr = ae;
        _phoneErr = pe;
      });
      return;
    }
    widget.kept.forget();
    Navigator.of(context).pop(_DeliveryDraft(address: _address, phone: _phone.text));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AddressFields(
          value: _address,
          showLabels: false,
          error: _addressErr,
          textFocusNode: _addressFocus,
          onChanged: (d) => setState(() {
            _address = d;
            _addressErr = null;
            _keep();
          }),
        ),
        const SizedBox(height: 12),
        AppTextField(
          controller: _phone,
          label: context.t('checkout.phone'),
          error: _phoneErr,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.done,
          inputFormatters: [PhoneInputFormatter()],
          autofillHints: const [AutofillHints.telephoneNumber],
          style: tabular(AppText.input),
          onChanged: (_) {
            _keep();
            if (_phoneErr != null) setState(() => _phoneErr = null);
          },
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 16),
        AppButton(label: widget.submitLabel, icon: LucideIcons.check, size: AppButtonSize.lg, expand: true, onPressed: _submit),
        const SizedBox(height: 8),
      ],
    );
  }
}
