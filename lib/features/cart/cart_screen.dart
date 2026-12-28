import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/delivery_prefs.dart';
import '../../core/api/session.dart';
import '../../core/config.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import '../chat/chat_controller.dart';
import '../orders/addition_sheet.dart';
import '../orders/order_widgets.dart';
import '../orders/orders_providers.dart';
import 'cart_controller.dart';

/// Валидация формы оформления корзины. Ключи: `name`, `phone`, `address`.
Map<String, String> validateCartCheckout({
  required String name,
  required String phone,
  required String address,
  required String errName,
  required String errPhone,
  required String errAddress,
  bool hasSavedAddress = false,
  bool hasGeoPoint = false,
}) {
  final e = <String, String>{};
  if (name.trim().length < 2) e['name'] = errName;
  if (!phoneValid(phone)) e['phone'] = errPhone;
  if (!hasSavedAddress && !hasGeoPoint && address.trim().length < 5) e['address'] = errAddress;
  return e;
}

/// Вкладка «Корзина»: позиции по разделам со степпером, итог (включая грузовую доставку),
/// форма оформления (имя, телефон, адрес, ориентир, комментарий) → POST /orders/cart.
class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  final _nameKey = GlobalKey();
  final _phoneKey = GlobalKey();
  final _addressKey = GlobalKey();
  final _submitKey = GlobalKey();
  final _nameFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _name = TextEditingController();
  final _phone = TextEditingController(text: '+992 ');
  final _comment = TextEditingController();
  String? _selectedAddressId;
  bool _addressTouched = false;
  AddressDraft _addressDraft = const AddressDraft();
  Map<String, String> _errors = const {};
  bool _busy = false;

  /// Ответили «Новый заказ», но форма не заполнена: после исправления второй раз не спрашиваем.
  bool _wantsNew = false;

  late final AppLifecycleListener _lifecycle;
  bool _visible = false;

  /// Тариф могли поменять, пока корзина открыта: сверяемся, чтобы «Итого» не разошлось с заказом.
  void _refreshFee() {
    if (mounted && _visible) ref.invalidate(publicSettingsProvider);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    final opened = visible && !_visible;
    _visible = visible;
    if (opened) WidgetsBinding.instance.addPostFrameCallback((_) => _refreshFee());
  }

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshFee);
    _prefill(ref.read(sessionProvider));
    // Актуальные цены, наличие и разделы при открытии.
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshPrices(silent: true));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _nameFocus.dispose();
    _phoneFocus.dispose();
    _name.dispose();
    _phone.dispose();
    _comment.dispose();
    super.dispose();
  }

  void _prefill(CustomerProfile? p) {
    final prefs = ref.read(deliveryPrefsProvider);
    if (_name.text.trim().isEmpty) {
      final n = (p?.name ?? '').trim().isNotEmpty ? p!.name!.trim() : prefs.name;
      if (n != null && n.isNotEmpty) _name.text = n;
    }
    if (_phone.text.trim().length <= 5) {
      final ph = p?.effectivePhone ?? prefs.phone;
      if (ph != null && ph.isNotEmpty) _phone.text = phoneMask(ph);
    }
    final saved = usableAddresses(p?.addresses);
    if (!_addressTouched) {
      final def = preferredAddress(saved);
      if (def != null) {
        _selectedAddressId = def.id;
      } else if (_addressDraft.text.trim().isEmpty) {
        _addressDraft = draftForUnsaved(p?.addresses, prefsAddress: prefs.address, prefsLandmark: prefs.landmark);
      }
    } else if (_selectedAddressId != null && !saved.any((a) => a.id == _selectedAddressId)) {
      _selectedAddressId = preferredAddress(saved)?.id;
    }
  }

  Future<void> _refreshPrices({bool silent = false}) async {
    if (ref.read(cartProvider).isEmpty) return;
    try {
      final dropped = await ref.read(cartProvider.notifier).refreshPrices();
      if (!mounted) return;
      if (dropped > 0) showToast(context, context.t('app.shop.removedUnavailable', {'count': dropped}));
    } catch (e) {
      if (!silent && mounted) showToast(context, errorText(e), tone: ToastTone.error);
    }
  }

  void _clearError(String key) {
    if (_errors.containsKey(key)) setState(() => _errors = Map.of(_errors)..remove(key));
  }

  String? _resolvedAddressId(CustomerProfile? profile) {
    final saved = usableAddresses(profile?.addresses);
    if (_selectedAddressId != null && saved.any((a) => a.id == _selectedAddressId)) return _selectedAddressId;
    return null;
  }

  bool _validate() {
    final profile = ref.read(sessionProvider);
    final addrId = _resolvedAddressId(profile);
    final e = validateCartCheckout(
      name: _name.text,
      phone: _phone.text,
      address: _addressDraft.text,
      errName: context.t('cart.errName'),
      errPhone: phoneError(context, _phone.text) ?? '',
      errAddress: context.t('address.errNeed'),
      hasSavedAddress: true, // проверяем новый адрес ниже через AddressDraft.validate (улица / ориентир / точка)
      hasGeoPoint: _addressDraft.hasPoint,
    );
    if (addrId == null) {
      final draftErr = _addressDraft.validate(context, requireCustomLabel: false);
      if (draftErr != null) e['address'] = draftErr;
    }
    setState(() => _errors = e);
    return e.isEmpty;
  }

  Future<void> _submit() async {
    final cart = ref.read(cartProvider.notifier);
    final items = cart.items;
    if (items.isEmpty || _busy) return;
    FocusScope.of(context).unfocus();
    // Прежний заказ не доставлен: к нему (имя, телефон и адрес там уже есть, доставка одна) или новый — как у списка.
    if (!_wantsNew) {
      setState(() => _busy = true);
      final open = await fetchOpenOrder(ref);
      if (!mounted) return;
      setState(() => _busy = false);
      final answer = await askOpenOrder(context, open);
      if (!mounted || answer == null) return;
      if (answer.addTo != null) return _addTo(answer.addTo!);
      _wantsNew = answer.newOrder;
    }
    if (!mounted) return;
    if (!_validate()) {
      showToast(context, context.t('app.flow.selection.checkForm'), tone: ToastTone.error);
      // к первому полю с ошибкой, курсор сразу в нём
      final (key, focus) = _errors.containsKey('name')
          ? (_nameKey, _nameFocus)
          : (_errors.containsKey('phone') ? (_phoneKey, _phoneFocus) : (_addressKey, null));
      focus?.requestFocus();
      final ctx = key.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(ctx, duration: AppMotion.slow, curve: AppMotion.curve, alignment: 0.05);
      }
      return;
    }
    final profile = ref.read(sessionProvider);
    final addrId = _resolvedAddressId(profile);
    final chosenAddr = addrId != null ? profile!.addresses.where((a) => a.id == addrId).firstOrNull : null;
    final newText = addrId == null ? _addressDraft.resolvedText(context) : null;
    final newLandmark = addrId == null ? _addressDraft.landmark.trim() : null;
    final newLat = addrId == null && _addressDraft.hasPoint ? _addressDraft.point!.lat : null;
    final newLng = addrId == null && _addressDraft.hasPoint ? _addressDraft.point!.lng : null;

    setState(() => _busy = true);
    try {
      final order = await ref.read(listsRepoProvider).orderFromCart(
        items,
        name: _name.text,
        phone: _phone.text,
        addressId: addrId,
        address: newText,
        landmark: newLandmark,
        lat: newLat,
        lng: newLng,
        comment: _comment.text,
        newOrder: _wantsNew,
      );
      _wantsNew = false;
      if (!mounted) return;
      await ref.read(deliveryPrefsProvider.notifier).save(
        name: _name.text,
        phone: _phone.text,
        address: chosenAddr?.text ?? newText,
        landmark: chosenAddr?.landmark ?? newLandmark,
      );
      if (!mounted) return;
      _sent();
      unawaited(ref.read(profileRepoProvider).me().then((_) {}, onError: (_) {}));
      context.go(AppRoutes.order(order.id));
    } catch (e) {
      _failed(e);
    }
  }

  Future<void> _addTo(OpenOrder open) async {
    setState(() => _busy = true);
    try {
      final order = await ref
          .read(listsRepoProvider)
          .orderFromCart(ref.read(cartProvider.notifier).items, addToOrderId: open.id, comment: _comment.text);
      if (!mounted) return;
      _sent();
      // заказ ждёт подтверждения, цены известны — клиент сразу проверяет и подтверждает его
      context.go(AppRoutes.order(order.id));
      if (order.status == OrderStatus.awaitingClient) unawaited(context.push(AppRoutes.selection(order.token)));
    } catch (e) {
      _failed(e);
    }
  }

  /// Товары ушли: корзина пуста, прежние данные о заказах устарели.
  void _sent() {
    hideToast(context); // «Вернуть» после оформления добавило бы товар в пустую корзину
    ref.read(cartProvider.notifier).clear(sync: false); // сервер очищает корзину сам
    _comment.clear();
    ref.invalidate(myOrdersProvider);
    ref.invalidate(chatControllerProvider);
    setState(() => _busy = false);
  }

  void _failed(Object e) {
    if (!mounted) return;
    // заказ мог уйти дальше — в следующий раз спросим о том, что с ним сейчас
    _wantsNew = false;
    setState(() => _busy = false);
    showToast(context, '${context.t('cart.submitError')}: ${errorText(e)}', tone: ToastTone.error);
  }

  Future<void> _confirmClear() async {
    final ok = await showConfirmDialog(context, title: context.t('app.shop.clearTitle'), confirmLabel: context.t('app.shop.clearConfirm'));
    if (!ok || !mounted) return;
    hideToast(context);
    ref.read(cartProvider.notifier).clear();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<CustomerProfile?>(sessionProvider, (_, next) => _prefill(next));

    final lines = ref.watch(cartProvider);
    final sections = ref.watch(sectionsProvider).value ?? const <AppSection>[];
    final deliveryFee = ref.watch(publicSettingsProvider).value?.deliveryFee;
    final profile = ref.watch(sessionProvider);
    final lang = context.lang.code;

    bool isTruck(CartLine l) => l.product.isTruckDelivery;

    final groups = groupBySection<CartLine, AppSection>(
      items: lines,
      sections: sections,
      itemSectionId: (l) => l.product.sectionId,
      sectionId: (s) => s.id,
    );
    final hasTruck = lines.any(isTruck);
    final hasRegular = lines.any((l) => !isTruck(l));

    return Scaffold(
      appBar: TabAppBar(
        title: context.t('cart.title'),
        actions: [
          if (lines.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: AppIconButton(icon: LucideIcons.trash2, tooltip: context.t('app.shop.clear'), onPressed: _busy ? null : _confirmClear),
            ),
        ],
      ),
      body: lines.isEmpty
          ? Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
                child: EmptyState(
                  icon: LucideIcons.shoppingBasket,
                  title: context.t('cart.emptyTitle'),
                  text: context.t('cart.emptyText'),
                  actions: [
                    AppButton(
                      label: context.t('cart.toCatalog'),
                      icon: LucideIcons.layoutGrid,
                      size: AppButtonSize.md,
                      onPressed: () => context.go(AppRoutes.catalog),
                    ),
                    AppButton(
                      label: context.t('cart.sendList'),
                      icon: LucideIcons.notebookPen,
                      size: AppButtonSize.md,
                      variant: AppButtonVariant.outline,
                      onPressed: () => context.go(AppRoutes.home),
                    ),
                  ],
                ),
              ),
            )
          : ActionBarHost(
              target: _submitKey,
              bar: _CheckoutBar(
                total: roundMoney(cartTotal(lines) + (hasRegular ? deliveryFee ?? 0 : 0)),
                hasTruck: hasTruck,
                busy: _busy,
                onSubmit: _submit,
              ),
              child: RefreshIndicator(
                onRefresh: () => _refreshPrices(),
                color: AppColors.lapis,
                child: SingleChildScrollView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(AppSpacing.page, 16, AppSpacing.page, 32 + MediaQuery.paddingOf(context).bottom),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (groups.length > 1)
                        for (var gi = 0; gi < groups.length; gi++) ...[
                          if (gi > 0) const SizedBox(height: 16),
                          SectionHeading(
                            iconKey: groups[gi].section?.icon,
                            name: groups[gi].section?.name ?? context.t('section.other'),
                          ),
                          const SizedBox(height: 10),
                          for (final l in groups[gi].items) ...[
                            CartLineTile(key: ValueKey(l.product.id), line: l, enabled: !_busy),
                            const SizedBox(height: 10),
                          ],
                        ]
                      else
                        for (final l in lines) ...[
                          CartLineTile(key: ValueKey(l.product.id), line: l, enabled: !_busy),
                          const SizedBox(height: 10),
                        ],
                      const SizedBox(height: 6),
                      _SummaryAndCheckout(
                        nameKey: _nameKey,
                        phoneKey: _phoneKey,
                        addressKey: _addressKey,
                        submitKey: _submitKey,
                        nameFocus: _nameFocus,
                        phoneFocus: _phoneFocus,
                        lines: lines,
                        lang: lang,
                        deliveryFee: hasRegular ? deliveryFee : null,
                        hasTruck: hasTruck,
                        addresses: usableAddresses(profile?.addresses),
                        selectedAddressId: _resolvedAddressId(profile),
                        addressDraft: _addressDraft,
                        name: _name,
                        phone: _phone,
                        comment: _comment,
                        errors: _errors,
                        busy: _busy,
                        onClearError: _clearError,
                        onSelectAddress: (id) {
                          setState(() {
                            _addressTouched = true;
                            _selectedAddressId = id;
                          });
                          _clearError('address');
                        },
                        onAddressDraftChanged: (d) {
                          setState(() {
                            _addressTouched = true;
                            _addressDraft = d;
                          });
                          _clearError('address');
                        },
                        onSubmit: _submit,
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// Закреплённая полоса корзины: «Итого» и «Оформить», пока обычной кнопки не видно.
class _CheckoutBar extends StatelessWidget {
  const _CheckoutBar({required this.total, required this.hasTruck, required this.busy, required this.onSubmit});

  final double total;
  final bool hasTruck;
  final bool busy;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.t(hasTruck ? 'cart.totalNoTruck' : 'cart.total'), maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.caption),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(money(total, context.lang.code), style: tabular(AppText.display(size: 20, weight: FontWeight.w700))),
            ),
          ],
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: AppButton(
          key: const ValueKey('sticky-checkout'),
          label: context.t('cart.submitShort'),
          size: AppButtonSize.lg,
          expand: true,
          loading: busy,
          onPressed: onSubmit,
        ),
      ),
    ],
  );
}

class _SummaryAndCheckout extends StatelessWidget {
  const _SummaryAndCheckout({
    required this.nameKey,
    required this.phoneKey,
    required this.addressKey,
    required this.submitKey,
    required this.nameFocus,
    required this.phoneFocus,
    required this.lines,
    required this.lang,
    required this.deliveryFee,
    required this.hasTruck,
    required this.addresses,
    required this.selectedAddressId,
    required this.addressDraft,
    required this.name,
    required this.phone,
    required this.comment,
    required this.errors,
    required this.busy,
    required this.onClearError,
    required this.onSelectAddress,
    required this.onAddressDraftChanged,
    required this.onSubmit,
  });

  final GlobalKey nameKey;
  final GlobalKey phoneKey;
  final GlobalKey addressKey;
  final GlobalKey submitKey;
  final FocusNode nameFocus;
  final FocusNode phoneFocus;
  final List<CartLine> lines;
  final String lang;
  final double? deliveryFee;
  final bool hasTruck;
  final List<Address> addresses;
  final String? selectedAddressId;
  final AddressDraft addressDraft;
  final TextEditingController name;
  final TextEditingController phone;
  final TextEditingController comment;
  final Map<String, String> errors;
  final bool busy;
  final ValueChanged<String> onClearError;
  final ValueChanged<String?> onSelectAddress;
  final ValueChanged<AddressDraft> onAddressDraftChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final itemsTotal = cartTotal(lines);
    final delivery = deliveryFee ?? 0;
    final total = roundMoney(itemsTotal + delivery);
    final weighted = lines.any((l) => l.product.isWeighted);

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.t('cart.items', {'count': lines.length}), style: AppText.text(size: 14, color: AppColors.ink3)),
          const SizedBox(height: 6),
          TotalsBlock(
            itemsTotal: itemsTotal,
            deliveryFee: delivery,
            showDelivery: deliveryFee != null,
            needsTruck: hasTruck,
            truckFee: null,
            truckPendingText: context.t('cart.truckLater'),
            total: total,
            totalSize: 24,
            notes: [
              if (weighted) ReceiptNote(icon: LucideIcons.scale, text: context.t('cart.weighted'), color: AppColors.amber),
            ],
          ),
          if (hasTruck) ...[
            const SizedBox(height: 14),
            InfoBox.amber(text: context.t('cart.truckHint'), icon: LucideIcons.truck),
          ],
          const SizedBox(height: 18),
          const Divider(height: 1),
          const SizedBox(height: 16),
          Text(context.t('cart.checkoutTitle'), style: AppText.sectionTitle),
          const SizedBox(height: 12),
          AppTextField(
            key: nameKey,
            focusNode: nameFocus,
            controller: name,
            label: context.t('cart.name'),
            error: errors['name'],
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            textInputAction: TextInputAction.next,
            enabled: !busy,
            onChanged: (_) => onClearError('name'),
          ),
          const SizedBox(height: 12),
          AppTextField(
            key: phoneKey,
            focusNode: phoneFocus,
            controller: phone,
            label: context.t('cart.phone'),
            error: errors['phone'],
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            inputFormatters: [PhoneInputFormatter()],
            autofillHints: const [AutofillHints.telephoneNumber],
            style: tabular(AppText.input),
            enabled: !busy,
            onChanged: (_) => onClearError('phone'),
          ),
          const SizedBox(height: 12),
          AddressChoice(
            key: addressKey,
            saved: addresses,
            selectedId: selectedAddressId,
            onSelect: onSelectAddress,
            draft: addressDraft,
            onDraftChanged: onAddressDraftChanged,
            error: errors['address'],
            enabled: !busy,
          ),
          const SizedBox(height: 12),
          AppTextField(
            controller: comment,
            label: context.t('cart.comment'),
            labelNote: context.t('request.optional'),
            placeholder: hasTruck ? context.t('cart.commentPlaceholder') : null,
            multiline: true,
            minLines: 2,
            maxLines: 4,
            maxLength: AppConst.listCommentMax,
            enabled: !busy,
          ),
          const SizedBox(height: 16),
          AppButton(
            key: submitKey,
            label: context.t('cart.submit'),
            icon: LucideIcons.sendHorizontal,
            size: AppButtonSize.lg,
            expand: true,
            loading: busy,
            onPressed: onSubmit,
          ),
          const SizedBox(height: 10),
          Text(
            context.t('cart.submitNote'),
            textAlign: TextAlign.center,
            style: AppText.text(size: 14, color: AppColors.ink2, height: 1.35),
          ),
          const SizedBox(height: 4),
          Text(
            context.t('cart.payNote'),
            textAlign: TextAlign.center,
            style: AppText.text(size: 13, color: AppColors.ink3),
          ),
        ],
      ),
    );
  }
}

/// Сколько после удаления можно «Вернуть».
const Duration kCartUndoDuration = Duration(seconds: 10);

/// Позиция корзины: фото, название, цена/ед., старая цена, степпер (0,5 для весовых и м²/м³/т/м), сумма, удаление.
class CartLineTile extends ConsumerWidget {
  const CartLineTile({super.key, required this.line, this.enabled = true});

  final CartLine line;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = line.product;
    final lang = context.lang.code;
    final unit = unitLabel(p.unit, lang);
    final cart = ref.read(cartProvider.notifier);
    // Кнопка удаления всегда одна: корзинка справа, а на минимуме — вместо «минуса».
    final atMin = line.quantity - p.step < p.minQty - 1e-9;
    void open() => context.push(AppRoutes.product(p.slug));
    void remove() {
      final index = ref.read(cartProvider).indexWhere((l) => l.product.id == p.id);
      if (index < 0) return;
      final removed = ref.read(cartProvider)[index];
      cart.remove(p.id);
      showToast(
        context,
        context.t('cart.removed', {'name': p.name}),
        actionLabel: context.t('cart.undo'),
        onAction: () => cart.restore(removed, index),
        duration: kCartUndoDuration,
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.productCard),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: open,
            child: SizedBox(width: 76, child: ImagePlate(url: p.thumb ?? p.image, padding: 6)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: open,
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            p.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.productName.copyWith(fontSize: 15),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 44,
                      height: 44,
                      // Место остаётся: иначе название переносится по-другому и кнопки прыгают под пальцем.
                      child: atMin
                          ? null
                          : IconButton(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                              tooltip: context.t('cart.remove'),
                              onPressed: enabled ? remove : null,
                              icon: const BrandIcon(LucideIcons.trash2, size: 18, color: AppColors.ink3),
                            ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('${money(p.price, lang)} / $unit', style: tabular(AppText.text(size: 13.5, color: AppColors.ink3))),
                    if (p.hasDiscount) Text(money(p.oldPrice, lang), style: AppText.oldPrice),
                    if (!p.inStock)
                      Text(
                        context.t('product.outOfStock'),
                        style: AppText.text(size: 12.5, weight: FontWeight.w600, color: AppColors.pomegranate),
                      ),
                  ],
                ),
                if (p.isTruckDelivery) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const BrandIcon(LucideIcons.truck, size: 14, color: AppColors.amber),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          context.t('cart.byTruck'),
                          style: AppText.text(size: 13, weight: FontWeight.w500, color: AppColors.amber),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    QuantityStepper(
                      value: line.quantity,
                      step: p.step,
                      min: p.minQty,
                      suffix: unit,
                      size: StepperSize.sm,
                      disabled: !enabled,
                      onChanged: (v) => cart.setQty(p.id, v),
                      onRemove: remove,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          money(roundMoney(line.lineTotal), lang),
                          style: tabular(AppText.text(size: 16, weight: FontWeight.w600)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
