import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yordamchi/core/api/session.dart';
import 'package:yordamchi/core/storage.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/features/cart/cart_controller.dart';

Product product(String id, {double price = 10, bool weighted = false, double? oldPrice}) => Product.fromJson({
      'id': id,
      'slug': 'slug-$id',
      'name': 'Товар $id',
      'price': price,
      'oldPrice': oldPrice,
      'unit': weighted ? 'KG' : 'PCS',
      'isWeighted': weighted,
      'inStock': true,
    });

Future<ProviderContainer> makeContainer({Map<String, Object> initial = const {}}) async {
  SharedPreferences.setMockInitialValues(initial);
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    // Без load(): токенов нет → корзина только локальная, сеть не трогаем.
    sessionStoreProvider.overrideWithValue(SessionStore(prefs)),
  ]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('add / setQty / remove / total / count for piece goods', () async {
    final c = await makeContainer();
    final cart = c.read(cartProvider.notifier);
    final milk = product('milk', price: 12.5);
    final bread = product('bread', price: 4);

    cart.add(milk);
    cart.add(milk);
    cart.add(bread, 3);
    expect(c.read(cartCountProvider), 2);
    expect(cart.quantityOf('milk'), 2);
    expect(c.read(cartQtyProvider('bread')), 3);
    expect(cart.total, 37);

    cart.setQty('milk', 5);
    expect(cart.quantityOf('milk'), 5);
    expect(c.read(cartTotalProvider), 74.5);

    cart.setQty('bread', 0);
    expect(cart.quantityOf('bread'), 0);
    expect(c.read(cartCountProvider), 1);

    cart.remove('milk');
    expect(c.read(cartProvider), isEmpty);
    expect(cart.total, 0);
  });

  test('weighted goods: default 0.5 step, decimal math without float drift', () async {
    final c = await makeContainer();
    final cart = c.read(cartProvider.notifier);
    final apples = product('apples', price: 13.9, weighted: true);

    cart.add(apples); // минимум весового — 0.5
    expect(cart.quantityOf('apples'), 0.5);
    cart.add(apples, 1);
    expect(cart.quantityOf('apples'), 1.5);
    expect(cart.hasWeighted, isTrue);
    expect(cart.total, 20.85);

    cart.setQty('apples', 0.1);
    cart.add(apples, 0.2);
    expect(cart.quantityOf('apples'), 0.3); // не 0.30000000000000004

    cart.setQty('apples', 1.2345);
    expect(cart.quantityOf('apples'), 1.235); // до 3 знаков
    expect(cartTotal(c.read(cartProvider)), 17.17); // 13.9 × 1.235 = 17.1665 → 17.17
  });

  test('cart persists locally and restores in a new container', () async {
    final c1 = await makeContainer();
    c1.read(cartProvider.notifier)
      ..add(product('a', price: 5, oldPrice: 7), 2)
      ..add(product('b', price: 9.5, weighted: true), 1.5);
    await Future<void>.delayed(Duration.zero);
    final prefs = c1.read(sharedPreferencesProvider);
    final raw = prefs.getString(CartController.storageKey);
    expect(raw, isNotNull);

    final c2 = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      sessionStoreProvider.overrideWithValue(SessionStore(prefs)),
    ]);
    addTearDown(c2.dispose);
    final lines = c2.read(cartProvider);
    expect(lines.length, 2);
    expect(lines.first.product.oldPrice, 7);
    expect(lines.last.product.isWeighted, isTrue);
    expect(lines.last.quantity, 1.5);
    expect(c2.read(cartTotalProvider), 24.25);

    c2.read(cartProvider.notifier).clear();
    expect(c2.read(cartCountProvider), 0);
  });

  test('broken storage is ignored', () async {
    final c = await makeContainer(initial: {CartController.storageKey: '{not json'});
    expect(c.read(cartProvider), isEmpty);
  });
}
