import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../models/json.dart';
import '../models/product.dart';

/// Серверная корзина (Bearer, гость допустим).
class CartRepo {
  CartRepo(this._api);

  final ApiClient _api;

  /// GET /cart.
  Future<List<CartLine>> get() async {
    final data = await _api.get('/cart', query: {'lang': _api.lang}, requireSession: true);
    return asList(data, CartLine.fromJson);
  }

  /// PUT /cart — заменяет корзину целиком.
  Future<void> put(List<CartItemInput> items) async {
    await _api.put('/cart', body: {'items': items.map((i) => i.toJson()).toList()}, requireSession: true);
  }

  /// Очистить корзину.
  Future<void> clear() => put(const []);
}

final cartRepoProvider = Provider<CartRepo>((ref) => CartRepo(ref.watch(apiClientProvider)));
