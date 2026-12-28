import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
import '../../data/models/customer.dart';
import '../../data/models/order.dart';
import '../../data/models/section.dart';
import '../../data/repositories/lists_repo.dart';
import '../../data/repositories/profile_repo.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import '../chat/chat_controller.dart' show chatControllerProvider, confirmedHereProvider;
import '../orders/cancel_order.dart';
import '../orders/delivery_time.dart';
import '../orders/extra_card.dart';
import '../orders/order_widgets.dart';
import '../orders/orders_providers.dart';
import 'pending_quantities.dart';
import 'product_chooser.dart';
import 'selection_item_card.dart';

/// Адрес по умолчанию для одобрения подборки: адрес заказа, а если его в заказе нет — адрес по умолчанию, затем первый.
/// null — адрес заказа не из сохранённых: оставляем его, а не подменяем другим. [orderAddress] — только пригодный для курьера.
String? defaultSelectionAddressId(List<Address> addresses, String? orderAddress) {
  if (addresses.isEmpty) return null;
  final trimmed = orderAddress?.trim();
  if (trimmed != null && trimmed.isNotEmpty) {
    for (final a in addresses) {
      if (a.text.trim() == trimmed) return a.id;
    }
    return null;
  }
  for (final a in addresses) {
    if (a.isDefault) return a.id;
  }
  return addresses.first.id;
}

/// Адрес заказа, если курьер по нему приедет (не «Tajikistan»).
String? usableOrderAddress(OrderView s) {
  final text = (s.address ?? '').trim();
  if (text.isEmpty || !isUsablePlace(text: text, landmark: s.landmark, hasPoint: s.lat != null && s.lng != null)) return null;
  return text;
}

/// Ответы PATCH/POST/409 не всегда содержат поля подборки (isOwner, knownPhone, savedAddresses) —
/// берём их из предыдущего вида (как `{...old, ...d}` в web).
/// [items], [itemsTotal], [total] — подменить состав и суммы (количество, которое ещё сохраняется).
OrderView mergeSelection(OrderView fresh, OrderView? old, {List<OrderItem>? items, double? itemsTotal, double? total}) {
  if (old == null) return fresh;
  return OrderView(
    id: fresh.id,
    number: fresh.number,
    token: fresh.token.isNotEmpty ? fresh.token : old.token,
    status: fresh.status,
    courierStage: fresh.courierStage,
    channel: fresh.channel,
    source: fresh.source,
    lang: fresh.lang,
    createdAt: fresh.createdAt ?? old.createdAt,
    listText: fresh.listText,
    listPhotos: fresh.listPhotos,
    listVoice: fresh.listVoice,
    listComment: fresh.listComment,
    items: items ?? fresh.items,
    notFound: fresh.notFound,
    picking: fresh.picking,
    sections: fresh.sections.isNotEmpty ? fresh.sections : old.sections,
    itemsTotal: itemsTotal ?? fresh.itemsTotal,
    deliveryFee: fresh.deliveryFee,
    pickup: fresh.pickup,
    needsTruck: fresh.needsTruck,
    truckFee: fresh.truckFee,
    total: total ?? fresh.total,
    hasWeighted: fresh.hasWeighted,
    weightPending: fresh.weightPending,
    address: fresh.address ?? old.address,
    landmark: fresh.landmark ?? old.landmark,
    lat: fresh.lat ?? old.lat,
    lng: fresh.lng ?? old.lng,
    map: fresh.map ?? old.map,
    contactName: fresh.contactName ?? old.contactName,
    phone: fresh.phone ?? old.phone,
    phone2: fresh.phone2,
    courierComment: fresh.courierComment,
    paymentMethod: fresh.paymentMethod,
    cancelReason: fresh.cancelReason,
    cancelledByClient: fresh.cancelledByClient,
    selectionSentAt: fresh.selectionSentAt,
    confirmedAt: fresh.confirmedAt,
    deliveredAt: fresh.deliveredAt,
    timeline: fresh.timeline,
    answer: fresh.answer ?? old.answer,
    answerLate: fresh.answerLate,
    delivery: fresh.delivery,
    extra: fresh.extra,
    can: fresh.can,
    courierName: fresh.courierName,
    courierPhone: fresh.courierPhone,
    isOwner: fresh.isOwner || old.isOwner,
    knownPhone: fresh.knownPhone ?? old.knownPhone,
    savedAddresses: fresh.savedAddresses.isNotEmpty ? fresh.savedAddresses : old.savedAddresses,
  );
}

/// Подборка /s/:token — проверка позиций и оформление (единственный checkout; зеркало web selection-page.tsx).
class SelectionScreen extends ConsumerStatefulWidget {
  const SelectionScreen({super.key, required this.token});

  final String token;

  @override
  ConsumerState<SelectionScreen> createState() => _SelectionScreenState();
}

class _SelectionScreenState extends ConsumerState<SelectionScreen> with LiveRefresh {
  final _scroll = ScrollController();
  final _formKey = GlobalKey();
  final _name = TextEditingController();
  AddressDraft _addr = const AddressDraft();
  final _phone = TextEditingController(text: '+992 ');
  final _phone2 = TextEditingController();
  final _comment = TextEditingController();
  final _phone2Focus = FocusNode();

  OrderView? _s;
  Object? _error;
  final Set<String> _busy = {};
  List<PriceChange>? _changes;
  Map<String, String> _errors = const {};
  bool _confirming = false;
  String? _addressChoice; // id сохранённого адреса или '__other__'
  int _seq = 0;
  late final PendingQuantities _qty;

  ListsRepo get _repo => ref.read(listsRepoProvider);

  /// Ничего не правят и не сохраняют: вид можно перечитать с сервера.
  bool get _idle => !_confirming && _busy.isEmpty && _qty.isEmpty;

  @override
  void initState() {
    super.initState();
    final repo = _repo;
    final token = widget.token;
    _qty = PendingQuantities(
      send: (id, q) async {
        _seq++; // фоновая перезагрузка не должна перетереть результат правки
        final d = await repo.setItemQty(token, id, q);
        if (mounted) _apply(d);
      },
      savedOf: (id) => _s?.items.where((i) => i.id == id).firstOrNull?.quantity,
      onChanged: () => setState(() {}),
      onFailed: _failed,
      onRolledBack: () => _load(silent: true),
    );
    _phone2Focus.addListener(() {
      if (_phone2Focus.hasFocus && _phone2.text.isEmpty) _phone2.text = '+992 ';
    });
    _load();
  }

  @override
  void dispose() {
    _qty.dispose();
    _scroll.dispose();
    _name.dispose();
    _phone.dispose();
    _phone2.dispose();
    _comment.dispose();
    _phone2Focus.dispose();
    super.dispose();
  }

  /// Завершённые заказы уже не меняются.
  @override
  void liveRefresh() {
    if (_idle && !(_s?.status.isFinished ?? false)) _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    final seq = ++_seq;
    if (!silent && _error != null) setState(() => _error = null);
    try {
      final d = await _repo.selection(widget.token);
      if (!mounted || seq != _seq) return;
      _apply(d, replace: true);
    } catch (e) {
      if (!mounted || seq != _seq) return;
      if (_s == null) {
        setState(() => _error = e);
      } else if (!silent) {
        showToast(context, errorText(e), tone: ToastTone.error);
      }
    }
  }

  /// Новый вид подборки (ответ правки/загрузки). [replace] — полный ответ GET (без слияния).
  void _apply(OrderView d, {bool replace = false}) {
    setState(() {
      _s = replace ? d : mergeSelection(d, _s);
      _error = null;
    });
    _initForm(_s!);
  }

  void _initForm(OrderView s) {
    final profile = ref.read(sessionProvider);
    final prefs = ref.read(deliveryPrefsProvider);
    if (_name.text.trim().isEmpty) {
      final n = (s.contactName ?? '').trim().isNotEmpty ? s.contactName!.trim() : (profile?.name ?? prefs.name);
      if (n != null && n.isNotEmpty) _name.text = n;
    }
    // Введённое не затираем; иначе — адрес заказа целиком (с ориентиром и точкой), адрес профиля или последний с этого устройства.
    if (_addr.text.trim().isEmpty && _addr.landmark.trim().isEmpty && !_addr.hasPoint) {
      final def = preferredAddress(s.savedAddresses);
      if ((s.address ?? '').trim().isNotEmpty) {
        _addr = AddressDraft(text: s.address!.trim(), landmark: (s.landmark ?? '').trim(), point: _orderPoint(s));
      } else if (def != null) {
        _addr = AddressDraft(text: def.text, landmark: (def.landmark ?? '').trim());
      } else {
        _addr = AddressDraft(text: (prefs.address ?? '').trim(), landmark: (prefs.landmark ?? '').trim());
      }
    }
    if (_phone.text.trim().length <= 5) {
      final p = (s.phone ?? '').isNotEmpty ? s.phone : (profile?.effectivePhone ?? prefs.phone);
      if (p != null && p.isNotEmpty) _phone.text = phoneMask(p);
    }
  }

  List<Address> _addressOptions(OrderView s) => s.isOwner ? usableAddresses(s.savedAddresses) : const [];

  GeoPoint? _orderPoint(OrderView s) => s.lat != null && s.lng != null ? GeoPoint(lat: s.lat!, lng: s.lng!) : null;

  void _setAddress(OrderView s, AddressDraft d) => setState(() {
    // точка заказа — от его адреса: написали другой — она уже не про него
    final own = _orderPoint(s);
    final stale = d.text != _addr.text && own != null && d.point?.lat == own.lat && d.point?.lng == own.lng;
    _addr = stale ? d.copyWith(clearPoint: true) : d;
    _errors = Map.of(_errors)..remove('address');
  });

  String? _selectedAddressId(OrderView s) {
    final options = _addressOptions(s);
    if (options.isEmpty || _addressChoice == '__other__') return null;
    if (_addressChoice != null && options.any((a) => a.id == _addressChoice)) return _addressChoice;
    return defaultSelectionAddressId(options, usableOrderAddress(s));
  }

  bool _isPhoneKnown(OrderView s) {
    final profile = ref.read(sessionProvider);
    return (s.phone ?? '').isNotEmpty || (s.knownPhone ?? '').isNotEmpty || (profile?.hasOrderPhone ?? false);
  }

  Object? _shownError;

  /// Одна и та же причина — одна подсказка, даже если следом нажали «Подтвердить».
  void _failed(Object e) {
    if (!mounted || identical(e, _shownError)) return;
    _shownError = e;
    showToast(context, errorText(e), tone: ToastTone.error);
  }

  Future<void> _edit(String itemId, Future<OrderView> Function() call) async {
    if (_busy.contains(itemId)) return;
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

  Future<void> _replace(OrderItem item) async {
    final pid = await showProductChooser(context, title: context.t('selection.replaceTitle'), item: item);
    if (pid == null || !mounted) return;
    await _edit(item.id, () => _repo.replaceItem(widget.token, item.id, pid));
  }

  /// Товара нет в каталоге: просим оператора найти его — заказ возвращается к нему.
  Future<void> _ask(String text) async {
    await _qty.save();
    _seq++;
    final d = await _repo.askOperator(widget.token, text);
    if (!mounted) return;
    _apply(d);
    ref.invalidate(myOrdersProvider);
    ref.invalidate(chatControllerProvider);
    showToast(context, context.t('selection.asked', {'item': text}), tone: ToastTone.success);
  }

  Future<void> _add() async {
    final pid = await showProductChooser(context, title: context.t('selection.addTitle'), onAsk: _ask);
    if (pid == null || !mounted) return;
    const key = '__add__';
    setState(() => _busy.add(key));
    try {
      await _qty.save();
      _seq++;
      final d = await _repo.addItem(widget.token, pid, quantity: 1);
      if (!mounted) return;
      _apply(d);
      showToast(context, context.t('selection.added'), tone: ToastTone.success);
    } catch (e) {
      _failed(e);
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  bool _validate() {
    final s = _s;
    final savedId = s == null ? null : _selectedAddressId(s);
    final phoneRequired = s == null || !_isPhoneKnown(s);
    final e = validateCheckout(
      address: _addr.text,
      phone: _phone.text,
      phone2: _phone2.text,
      errAddress: context.t('address.errNeed'),
      errPhone: phoneError(context, _phone.text) ?? '',
      errPhone2: phoneError(context, _phone2.text),
      errVagueAddress: context.t('address.errVague'),
      hasSavedAddress: savedId != null,
      phoneRequired: phoneRequired,
      landmark: _addr.landmark,
      hasPoint: _addr.hasPoint,
    );
    setState(() => _errors = e);
    return e.isEmpty;
  }

  Future<void> _confirm() async {
    final s = _s;
    if (s == null || _confirming) return;
    FocusScope.of(context).unfocus();
    if (!_validate()) {
      showToast(context, context.t('app.flow.selection.checkForm'), tone: ToastTone.error);
      final ctx = _formKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx, duration: AppMotion.slow, curve: AppMotion.curve, alignment: 0.05);
      }
      return;
    }
    final savedId = _selectedAddressId(s);
    final pickedSaved = savedId == null ? null : _addressOptions(s).where((a) => a.id == savedId).firstOrNull;
    final typed = _addr.resolvedText(context);
    final landmark = _addr.landmark.trim();
    final confirmedLine = context.t('order.confirmedLine', {'n': s.number});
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
      // ТЗ v2, часть 2: одобрение без SMS-кода; addressId для сохранённого адреса.
      final d = await _repo.confirmSelection(
        widget.token,
        name: _name.text.trim().isNotEmpty ? _name.text.trim() : null,
        addressId: savedId,
        address: savedId == null ? typed : null,
        landmark: savedId == null && landmark != typed ? landmark : null,
        lat: savedId == null && _addr.hasPoint ? _addr.point!.lat : null,
        lng: savedId == null && _addr.hasPoint ? _addr.point!.lng : null,
        phone: phoneValid(_phone.text) ? _phone.text : null,
        phone2: phoneValid(_phone2.text) ? _phone2.text : null,
        comment: _comment.text,
      );
      ok = true;
      if (!mounted) return;
      await ref
          .read(deliveryPrefsProvider.notifier)
          .save(
            name: _name.text.trim().isNotEmpty ? _name.text.trim() : null,
            address: pickedSaved?.text ?? (_addr.text.trim().isNotEmpty ? _addr.text.trim() : null),
            landmark: pickedSaved?.landmark ?? (landmark.isNotEmpty ? landmark : null),
            phone: phoneValid(_phone.text) ? _phone.text : null,
          );
      if (!mounted) return;
      showGlobalToast(confirmedLine, oneLine: true);
      ref.invalidate(myOrdersProvider);
      // сервер записал адрес в профиль — показываем его сразу и на других экранах
      unawaited(ref.read(profileRepoProvider).me().then((_) {}, onError: (_) {}));
      // Владелец — на экран заказа; иначе подтверждение остаётся здесь.
      OrderView? fresh;
      try {
        fresh = await _repo.selection(widget.token);
      } catch (_) {}
      if (!mounted) return;
      if ((fresh ?? d).isOwner || s.isOwner) {
        context.go(AppRoutes.order(d.id));
      } else {
        _apply(fresh ?? d, replace: fresh != null);
      }
    } on PricesChangedException catch (e) {
      if (!mounted) return;
      setState(() => _changes = e.changes);
      if (e.order != null) _apply(e.order!);
      if (_scroll.hasClients) _scroll.animateTo(0, duration: AppMotion.slow, curve: AppMotion.curve);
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
    ref.listen<int>(reconnectProvider, (_, _) => liveRefresh());
    ref.listen<AppLang>(localeProvider, (_, _) => _load(silent: true));

    final s = _shown;
    final reviewing = s != null && s.status == OrderStatus.awaitingClient && s.activeItems.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: Text(context.t('selection.pageTitle'))),
      body: _body(context),
      bottomNavigationBar: reviewing ? CheckoutBar(total: s.total, delivery: s.delivery, loading: _confirming, onConfirm: _confirm) : null,
    );
  }

  /// Заказ с количеством, которое выбрал клиент, даже если оно ещё сохраняется.
  OrderView? get _shown => _s == null ? null : _qty.applyTo(_s!);

  Widget _body(BuildContext context) {
    final s = _shown;
    if (s == null && _error != null) {
      final network = _error is ApiException && (_error! as ApiException).isNetwork;
      return Center(
        child: SingleChildScrollView(
          child: network
              ? ErrorView(error: _error!, onRetry: _load)
              : EmptyState(
                  icon: LucideIcons.searchX,
                  title: context.t('selection.notFoundTitle'),
                  text: context.t('selection.notFoundText'),
                  actions: [
                    AppButton(
                      label: context.t('order.contactOperator'),
                      icon: LucideIcons.messagesSquare,
                      variant: AppButtonVariant.soft,
                      onPressed: () => context.push(AppRoutes.chat()),
                    ),
                    AppButton(
                      label: context.t('cart.toCatalog'),
                      icon: LucideIcons.layoutGrid,
                      variant: AppButtonVariant.outline,
                      onPressed: () => context.go(AppRoutes.catalog),
                    ),
                  ],
                ),
        ),
      );
    }
    if (s == null) return const Center(child: CircularProgressIndicator());
    if (s.status != OrderStatus.awaitingClient) {
      return SelectionStateView(selection: s, onRefresh: () => _load(), onChanged: _show);
    }
    return RefreshIndicator(
      color: AppColors.lapis,
      onRefresh: () => _load(),
      // Не ListView: форма должна быть построена всегда (прокрутка к ошибкам через ensureVisible).
      child: SingleChildScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(AppSpacing.page, 16, AppSpacing.page, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SelectionReview(
              selection: s,
              busyIds: _busy,
              changes: _changes,
              onQuantity: _confirming ? null : (i, v) => _qty.set(i.id, v),
              onRemove: (i) => _edit(i.id, () => _repo.removeItem(widget.token, i.id)),
              onRestore: (i) => _edit(i.id, () => _repo.restoreItem(widget.token, i.id)),
              onReplace: _replace,
              onPickVariant: (i, productId) => _edit(i.id, () => _repo.replaceItem(widget.token, i.id, productId)),
              onAdd: _add,
              onWriteOperator: () => context.push(AppRoutes.chat(orderId: s.isOwner ? s.id : null)),
            ),
            const SizedBox(height: 16),
            if (s.activeItems.isNotEmpty) ...[
              KeyedSubtree(key: _formKey, child: _checkoutForm(context, s)),
              const SizedBox(height: 8),
              Center(
                child: AppButton(
                  key: const ValueKey('sel-cancel-link'),
                  label: context.t('order.cancel'),
                  variant: AppButtonVariant.ghost,
                  size: AppButtonSize.md,
                  onPressed: _confirming ? null : () => _cancel(s),
                ),
              ),
            ] else
              // убрали всё: подтверждать нечего — говорим, что можно сделать
              SectionCard(
                key: const ValueKey('selection-empty'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(context.t('selection.empty'), style: AppText.text(size: 15.5, height: 1.4)),
                    const SizedBox(height: 14),
                    AppButton(
                      label: context.t('order.cancel'),
                      icon: LucideIcons.circleX,
                      variant: AppButtonVariant.danger,
                      size: AppButtonSize.lg,
                      expand: true,
                      onPressed: () => _cancel(s),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Ответ сервера после действия клиента: фоновое обновление, начатое раньше, его не затрёт.
  void _show(OrderView d) {
    _qty.clear();
    _seq++;
    _apply(d);
  }

  Future<void> _cancel(OrderView s) async {
    final d = await cancelOrderWithConfirm(context, ref, id: s.id, number: s.number, token: widget.token);
    if (d != null && mounted) _show(d);
  }

  Widget _checkoutForm(BuildContext context, OrderView s) {
    final profile = ref.watch(sessionProvider);
    final options = _addressOptions(s);
    final savedId = _selectedAddressId(s);
    final knownHint = (s.knownPhone ?? '').isNotEmpty && (profile?.phone ?? '').isEmpty
        ? context.t('checkout.knownPhone', {'tail': s.knownPhone})
        : null;
    void clearError(String k) {
      if (_errors.containsKey(k)) setState(() => _errors = Map.of(_errors)..remove(k));
    }

    return SectionCard(
      title: context.t('checkout.title'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (options.isNotEmpty) ...[
            AddressOptions(
              options: options,
              selectedId: savedId,
              onSelect: (a) {
                setState(() => _addressChoice = a.id);
                clearError('address');
              },
              otherLabel: context.t('checkout.otherAddress'),
              onOther: () {
                setState(() => _addressChoice = '__other__');
                clearError('address');
              },
            ),
            const SizedBox(height: 14),
          ],
          AppTextField(
            controller: _name,
            label: context.t('cart.name'),
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 14),
          if (savedId == null) ...[
            AddressFields(
              value: _addr,
              onChanged: (d) => _setAddress(s, d),
              showLabels: false,
              error: _errors['address'],
              enabled: !_confirming,
            ),
            const SizedBox(height: 14),
          ],
          AppTextField(
            controller: _phone,
            label: context.t('checkout.phone'),
            hint: knownHint,
            error: _errors['phone'],
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            inputFormatters: [PhoneInputFormatter()],
            autofillHints: const [AutofillHints.telephoneNumber],
            style: tabular(AppText.input),
            onChanged: (_) => clearError('phone'),
          ),
          const SizedBox(height: 14),
          AppTextField(
            controller: _phone2,
            focusNode: _phone2Focus,
            label: context.t('checkout.phone2'),
            labelNote: context.t('request.optional'),
            placeholder: '+992',
            error: _errors['phone2'],
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            inputFormatters: [PhoneInputFormatter()],
            style: tabular(AppText.input),
            onChanged: (_) => clearError('phone2'),
          ),
          const SizedBox(height: 14),
          AppTextField(
            controller: _comment,
            label: context.t('checkout.comment'),
            labelNote: context.t('request.optional'),
            placeholder: context.t('checkout.commentPlaceholder'),
            maxLength: 500,
            textInputAction: TextInputAction.done,
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(16)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: BrandIcon(LucideIcons.banknote, size: 18, color: AppColors.ink2),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(context.t('checkout.payment'), style: AppText.text(size: 14, color: AppColors.ink2, height: 1.4)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Проверка формы оформления (как web validate()). Ключи: address, phone, phone2.
Map<String, String> validateCheckout({
  required String address,
  required String phone,
  required String phone2,
  required String errAddress,
  required String errPhone,
  String? errPhone2,
  String? errVagueAddress,
  bool hasSavedAddress = false,
  bool phoneRequired = true,
  String landmark = '',
  bool hasPoint = false,
}) {
  final e = <String, String>{};
  if (!hasSavedAddress && !hasPoint) {
    final addr = address.trim();
    if (isVagueAddress(landmark)) {
      if (addr.length < 5) {
        e['address'] = errAddress;
      } else if (errVagueAddress != null && isVagueAddress(addr)) {
        e['address'] = errVagueAddress;
      }
    }
  }
  final hasPhoneInput = phoneDigits(phone).length > 3;
  if ((phoneRequired || hasPhoneInput) && !phoneValid(phone)) e['phone'] = errPhone;
  if (phoneDigits(phone2).length > 3 && !phoneValid(phone2)) e['phone2'] = errPhone2 ?? errPhone;
  return e;
}

/// Обзор подборки без формы: заголовок, изменения цен, позиции, убранные, ненайденные, «Добавить товар», суммы.
class SelectionReview extends StatelessWidget {
  const SelectionReview({
    super.key,
    required this.selection,
    this.busyIds = const {},
    this.changes,
    this.onQuantity,
    this.onRemove,
    this.onRestore,
    this.onReplace,
    this.onPickVariant,
    this.onAdd,
    this.onWriteOperator,
  });

  final OrderView selection;
  final Set<String> busyIds;
  final List<PriceChange>? changes;
  final void Function(OrderItem item, double qty)? onQuantity;
  final ValueChanged<OrderItem>? onRemove;
  final ValueChanged<OrderItem>? onRestore;
  final ValueChanged<OrderItem>? onReplace;
  final void Function(OrderItem item, String productId)? onPickVariant;
  final VoidCallback? onAdd;
  final VoidCallback? onWriteOperator;

  @override
  Widget build(BuildContext context) {
    final s = selection;
    final active = s.activeItems;
    final removed = s.removedItems;
    final lang = context.lang.code;
    final groups = groupBySection<OrderItem, OrderSection>(
      items: active,
      sections: s.sections,
      itemSectionId: (i) => i.sectionId,
      sectionId: (sec) => sec.id,
    );
    const gap = SizedBox(height: 12);
    Widget cardOf(OrderItem i) => SelectionItemCard(
      key: ValueKey('sel-item-${i.id}'),
      item: i,
      busy: busyIds.contains(i.id),
      onQuantity: onQuantity == null ? null : (v) => onQuantity!(i, v),
      onRemove: onRemove == null ? null : () => onRemove!(i),
      onReplace: onReplace == null ? null : () => onReplace!(i),
      onPickVariant: onPickVariant == null ? null : (pid) => onPickVariant!(i, pid),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.t('selection.kicker'), style: AppText.hand(size: 26, color: AppColors.handnote, height: 1)),
        const SizedBox(height: 6),
        Text(context.t('selection.title', {'n': s.number}), style: AppText.pageTitle),
        const SizedBox(height: 8),
        Text(context.t('selection.subtitle'), style: AppText.text(size: 15, color: AppColors.ink2, height: 1.45)),
        if (changes != null) ...[const SizedBox(height: 16), _ChangesAlert(changes: changes!, lang: lang)],
        const SizedBox(height: 16),
        // что клиент просил словами: видно, что просьбу не потеряли
        if ((s.listComment ?? '').trim().isNotEmpty) ...[
          SectionCard(
            key: const ValueKey('sel-request'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(context.t('order.request'), style: AppText.text(size: 15, weight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(s.listComment!.trim(), style: AppText.text(size: 15, height: 1.4)),
              ],
            ),
          ),
          gap,
        ],
        if (groups.length > 1)
          for (var gi = 0; gi < groups.length; gi++) ...[
            if (gi > 0) const SizedBox(height: 8),
            SectionHeading(iconKey: groups[gi].section?.icon, name: groups[gi].section?.name ?? context.t('order.otherSection')),
            const SizedBox(height: 10),
            for (final i in groups[gi].items) ...[cardOf(i), gap],
          ]
        else
          for (final i in active) ...[cardOf(i), gap],
        if (removed.isNotEmpty) ...[RemovedItemsBlock(items: removed, busyIds: busyIds, onRestore: (i) => onRestore?.call(i)), gap],
        if (s.notFound.isNotEmpty) ...[NotFoundBlock(items: s.notFound, onWriteOperator: onWriteOperator), gap],
        AppButton(
          label: context.t('selection.addProduct'),
          icon: LucideIcons.plus,
          variant: AppButtonVariant.outline,
          size: AppButtonSize.lg,
          expand: true,
          loading: busyIds.contains('__add__'),
          onPressed: onAdd,
        ),
        if (active.isNotEmpty) ...[
          const SizedBox(height: 16),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TotalsBlock(
                  itemsTotal: s.itemsTotal,
                  deliveryFee: s.deliveryFee,
                  pickup: s.pickup,
                  needsTruck: s.needsTruck,
                  truckFee: s.truckFee,
                  total: s.total,
                  totalSize: 24,
                  notes: [
                    if (s.hasWeighted) ReceiptNote(icon: LucideIcons.scale, text: context.t('order.weightPending'), color: AppColors.amber),
                  ],
                ),
                DeliveryTimeView(plan: s.delivery, padding: const EdgeInsets.only(top: 12)),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ChangesAlert extends StatelessWidget {
  const _ChangesAlert({required this.changes, required this.lang});

  final List<PriceChange> changes;
  final String lang;

  @override
  Widget build(BuildContext context) {
    final style = AppText.text(size: 15, color: AppColors.amber, height: 1.4);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.amberSoft,
          borderRadius: BorderRadius.circular(AppRadii.card),
          border: Border.all(color: AppColors.amber.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BrandIcon(LucideIcons.triangleAlert, size: 20, color: AppColors.amber),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(context.t('selection.changedTitle'), style: style.copyWith(fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final c in changes)
              Padding(
                padding: const EdgeInsets.only(left: 6, bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('•  ', style: style),
                    Expanded(
                      child: Text(
                        c.isUnavailable
                            ? context.t('selection.changedGone', {'name': c.name})
                            : context.t('selection.changedPrice', {
                                'name': c.name,
                                'a': money(c.oldPrice ?? 0, lang),
                                'b': money(c.newPrice ?? 0, lang),
                              }),
                        style: style,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            Text(context.t('selection.changedCheck'), style: style),
          ],
        ),
      ),
    );
  }
}

/// Нижняя панель: «К оплате» + сумма и кнопка подтверждения.
class CheckoutBar extends StatelessWidget {
  const CheckoutBar({super.key, required this.total, this.delivery, this.onConfirm, this.loading = false});

  final double total;
  final DeliveryPlan? delivery;
  final VoidCallback? onConfirm;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final totalText = money(total, context.lang.code);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.page, 10, AppSpacing.page, 10),
          child: Row(
            children: [
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.t('app.flow.selection.toPay'), style: AppText.caption),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        totalText,
                        key: const ValueKey('checkout-bar-total'),
                        style: tabular(AppText.display(size: 20, weight: FontWeight.w700)),
                      ),
                    ),
                    if (delivery?.eta(DateTime.now())?.at != null) DeliveryTimeView(plan: delivery, style: DeliveryTimeStyle.small),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: Semantics(
                  label: context.t('checkout.confirm', {'total': totalText}),
                  child: AppButton(
                    label: context.t('app.flow.selection.confirm'),
                    icon: LucideIcons.check,
                    size: AppButtonSize.lg,
                    expand: true,
                    loading: loading,
                    onPressed: onConfirm,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Подборка не ждёт клиента: отменена / обновляется оператором / подтверждена.
class SelectionStateView extends StatelessWidget {
  const SelectionStateView({super.key, required this.selection, this.onRefresh, this.onChanged});

  final OrderView selection;

  /// Клиент ответил на новую сумму после дописанных товаров.
  final ValueChanged<OrderView>? onChanged;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final s = selection;
    final (key, icon, color) = switch (s.status) {
      OrderStatus.cancelled => ('cancelled', LucideIcons.circleX, AppColors.pomegranate),
      OrderStatus.listReceived || OrderStatus.picking => ('picking', LucideIcons.loaderCircle, AppColors.lapis),
      _ => ('confirmed', LucideIcons.circleCheck, AppColors.leaf),
    };
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (Art.forIcon(icon) case final art?) Icon3D(art, size: 88) else Icon(icon, size: 52, color: color),
          const SizedBox(height: 14),
          Text(context.t('selection.state.$key', {'n': s.number}), textAlign: TextAlign.center, style: AppText.pageTitle),
          if (key == 'picking' || (key == 'confirmed' && !s.isOwner)) ...[
            const SizedBox(height: 8),
            Text(
              context.t(key == 'picking' ? 'selection.pickingText' : 'app.flow.selection.confirmedText'),
              textAlign: TextAlign.center,
              style: AppText.text(size: 15, color: AppColors.ink2, height: 1.45),
            ),
          ],
          DeliveryTimeView(plan: s.delivery, style: DeliveryTimeStyle.center, padding: const EdgeInsets.only(top: 12)),
          if (s.extra != null && onChanged != null) ...[const SizedBox(height: 20), ExtraCard(order: s, onChanged: onChanged!)],
          const SizedBox(height: 24),
          ButtonStack(
            children: [
              if (s.isOwner)
                AppButton(
                  label: context.t('selection.toOrder'),
                  size: AppButtonSize.md,
                  trailingIcon: LucideIcons.arrowRight,
                  onPressed: () => context.go(AppRoutes.order(s.id)),
                )
              else
                AppButton(
                  label: context.t('app.flow.selection.toHome'),
                  variant: AppButtonVariant.outline,
                  size: AppButtonSize.md,
                  onPressed: () => context.go(AppRoutes.home),
                ),
            ],
          ),
        ],
      ),
    );
    return RefreshIndicator(
      color: AppColors.lapis,
      onRefresh: onRefresh ?? () async {},
      child: LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxHeight),
            child: Center(child: content),
          ),
        ),
      ),
    );
  }
}
