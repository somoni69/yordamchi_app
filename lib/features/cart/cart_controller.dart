import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api/session.dart';
import '../../core/storage.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';

/// Округление количества до 3 знаков (как в API) и денег до копеек.
double roundQty(double v) => (v * 1000).roundToDouble() / 1000;
double roundMoney(double v) => (v * 100).roundToDouble() / 100;

/// Снимок товара для локального хранения корзины (поля, нужные для отрисовки и расчёта).
Json productSnapshot(Product p) => {
  'id': p.id,
  'sku': p.sku,
  'slug': p.slug,
  'name': p.name,
  'price': p.price,
  'oldPrice': p.oldPrice,
  'discountPercent': p.discountPercent,
  'basePrice': p.basePrice,
  'unit': p.unit,
  'isWeighted': p.isWeighted,
  if (p.needsTruck != null) 'needsTruck': p.needsTruck,
  'inStock': p.inStock,
  'stock': p.stock,
  'isActive': p.isActive,
  'image': p.image,
  'thumb': p.thumb,
  if (p.sectionId != null) 'sectionId': p.sectionId,
  if (p.section != null) 'section': p.section!.toJson(),
  if (p.category != null) 'category': {'id': p.category!.id, 'slug': p.category!.slug, 'name': p.category!.name},
};

/// Корзина каталога.
///
/// * Локально — в SharedPreferences (мгновенный старт, работает без сессии).
/// * С сервером (`PUT /cart`, с задержкой) — только если сессия уже есть: гостя ради корзины не создаём.
/// * При старте/появлении сессии — слияние с `GET /cart` (локальные количества важнее).
/// * Экран корзины освежает цены через `POST /catalog/products/by-ids` ([refreshPrices]).
class CartController extends Notifier<List<CartLine>> {
  static const storageKey = 'ydm.cart';
  static const syncDelay = Duration(milliseconds: 700);

  Timer? _syncTimer;
  bool _hadSession = false;

  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);
  SessionStore get _store => ref.read(sessionStoreProvider);

  @override
  List<CartLine> build() {
    ref.onDispose(() => _syncTimer?.cancel());
    final lines = _load();
    _hadSession = _store.hasSession;
    // Сессия появилась (гость создан при отправке списка / вход) — слить с серверной корзиной.
    ref.listen<CustomerProfile?>(sessionProvider, (prev, next) {
      final has = _store.hasSession;
      if (has && (!_hadSession || prev?.id != next?.id)) unawaited(_mergeWithServer());
      _hadSession = has;
    });
    if (_hadSession) Future.microtask(_mergeWithServer);
    return lines;
  }

  // ------------------------------------------------------------------ queries

  int get count => state.length;

  double get total => cartTotal(state);

  bool get hasWeighted => state.any((l) => l.product.isWeighted);

  double quantityOf(String productId) {
    for (final l in state) {
      if (l.product.id == productId) return l.quantity;
    }
    return 0;
  }

  List<CartItemInput> get items => [for (final l in state) CartItemInput(productId: l.product.id, quantity: l.quantity)];

  // ---------------------------------------------------------------- mutations

  /// Добавить [qty] (по умолчанию — минимальное количество товара). Если уже в корзине — прибавить.
  void add(Product product, [double? qty]) {
    final q = roundQty(qty ?? product.minQty);
    if (q <= 0) return;
    final i = state.indexWhere((l) => l.product.id == product.id);
    if (i >= 0) {
      final next = [...state];
      next[i] = CartLine(product: product, quantity: roundQty(state[i].quantity + q));
      _commit(next);
    } else {
      _commit([...state, CartLine(product: product, quantity: q)]);
    }
  }

  /// Установить количество; ≤ 0 — удалить.
  void setQty(String productId, double qty) {
    final q = roundQty(qty);
    if (q <= 0) return remove(productId);
    final i = state.indexWhere((l) => l.product.id == productId);
    if (i < 0 || state[i].quantity == q) return;
    final next = [...state];
    next[i] = state[i].copyWith(quantity: q);
    _commit(next);
  }

  void remove(String productId) {
    if (!state.any((l) => l.product.id == productId)) return;
    _commit([
      for (final l in state)
        if (l.product.id != productId) l,
    ]);
  }

  /// «Вернуть» удалённое: на прежнее место и в прежнем количестве. Товар уже добавили снова — не трогаем.
  void restore(CartLine line, int index) {
    if (state.any((l) => l.product.id == line.product.id)) return;
    _commit([...state]..insert(index.clamp(0, state.length), line));
  }

  /// Очистить. [sync] = false — сервер уже очистил корзину сам (POST /orders/cart).
  void clear({bool sync = true}) {
    if (state.isEmpty) return;
    _commit(const [], sync: sync);
  }

  /// Освежить цены/наличие по каталогу; пропавшие товары удаляются. Возвращает число удалённых позиций.
  Future<int> refreshPrices() async {
    final ids = [for (final l in state) l.product.id];
    if (ids.isEmpty) return 0;
    final fresh = await ref.read(catalogRepoProvider).productsByIds(ids);
    if (!ref.mounted) return 0;
    final byId = {for (final p in fresh) p.id: p};
    final next = <CartLine>[
      for (final l in state)
        if (byId[l.product.id] case final p? when p.isActive) CartLine(product: p, quantity: l.quantity),
    ];
    final dropped = state.length - next.length;
    _commit(next, sync: dropped > 0);
    return dropped;
  }

  // ----------------------------------------------------------------- internal

  void _commit(List<CartLine> next, {bool sync = true}) {
    state = List.unmodifiable(next);
    _save();
    if (sync) _scheduleSync();
  }

  List<CartLine> _load() {
    final raw = _prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return List.unmodifiable([
        for (final e in list.whereType<Map>())
          if (CartLine.fromJson(e.cast<String, dynamic>()) case final l when l.product.id.isNotEmpty && l.quantity > 0) l,
      ]);
    } catch (_) {
      return const [];
    }
  }

  void _save() {
    final data = [
      for (final l in state) {'product': productSnapshot(l.product), 'quantity': l.quantity},
    ];
    unawaited(_prefs.setString(storageKey, jsonEncode(data)).then((_) {}, onError: (Object _) {}));
  }

  void _scheduleSync() {
    if (!_store.hasSession) return;
    _syncTimer?.cancel();
    _syncTimer = Timer(syncDelay, () => unawaited(_push()));
  }

  Future<void> _push() async {
    if (!_store.hasSession) return;
    try {
      await ref.read(cartRepoProvider).put(items);
    } catch (_) {
      // Сеть/сервер — не критично: локальная корзина остаётся источником правды.
    }
  }

  /// Слияние с серверной корзиной: серверные позиции, которых нет локально, добавляются;
  /// при совпадении количество берётся локальное. Если итог отличается от сервера — PUT.
  Future<void> _mergeWithServer() async {
    if (!_store.hasSession) return;
    List<CartLine> server;
    try {
      server = await ref.read(cartRepoProvider).get();
    } catch (_) {
      return;
    }
    if (!ref.mounted) return;
    final local = state;
    final localIds = {for (final l in local) l.product.id};
    final serverQty = {for (final l in server) l.product.id: l.quantity};
    final merged = [
      for (final l in local) l,
      for (final s in server)
        if (!localIds.contains(s.product.id) && s.quantity > 0) s,
    ];
    final differs = merged.length != server.length || local.any((l) => serverQty[l.product.id] != l.quantity);
    if (merged.length != local.length) {
      state = List.unmodifiable(merged);
      _save();
    }
    if (differs) _scheduleSync();
  }
}

/// Сумма корзины (округлена до копеек).
double cartTotal(List<CartLine> lines) => roundMoney(lines.fold(0.0, (a, l) => a + l.product.price * l.quantity));

final cartProvider = NotifierProvider<CartController, List<CartLine>>(CartController.new);

/// Число позиций в корзине (бейдж нижней навигации).
final cartCountProvider = Provider<int>((ref) => ref.watch(cartProvider).length);

/// Количество товара в корзине (0 — нет). Перестраивает только карточки этого товара.
final cartQtyProvider = Provider.family<double, String>((ref, productId) {
  for (final l in ref.watch(cartProvider)) {
    if (l.product.id == productId) return l.quantity;
  }
  return 0;
});

/// Итог корзины.
final cartTotalProvider = Provider<double>((ref) => cartTotal(ref.watch(cartProvider)));
