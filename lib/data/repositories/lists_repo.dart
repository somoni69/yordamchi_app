import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../models/json.dart';
import '../models/order.dart';
import '../models/product.dart';
import 'multipart.dart';

/// 409 PRICES_CHANGED при подтверждении подборки: показать изменения, заменить вид на [order], подтвердить снова.
class PricesChangedException extends ApiException {
  PricesChangedException(super.status, super.message, {super.code, super.data, required this.changes, this.order});

  final List<PriceChange> changes;
  final OrderView? order;
}

/// Списки, подборки (selection) и заказы.
class ListsRepo {
  ListsRepo(this._api);

  final ApiClient _api;

  Map<String, dynamic> get _lang => {'lang': _api.lang};

  OrderView _order(Object? data) => OrderView.fromJson(asMap(data));

  // ------------------------------------------------------------------ lists

  /// POST /lists/count — сколько товаров в тексте: «хлеб сахар» — два, это знает только каталог.
  /// `message` — в тексте только отказ («молоко 2 не надо»): это сообщение оператору, а не заказ.
  Future<({int count, bool message})> countItems(String text) async {
    final j = asMap(await _api.post('/lists/count', body: {'text': text}, anonymous: true));
    return (count: asInt(j['count']), message: asBool(j['message']));
  }

  /// POST /lists (multipart). Нужен текст или фото. [photos] — пути файлов (XFile.path).
  /// Поля доставки необязательны: если не переданы, сервер берёт данные профиля.
  /// [addToOrderId] — дописать товары к заказу, который ещё не уехал (409 — уже нельзя).
  /// [newOrder] — прежний заказ не доставлен, и клиент ответил «Новый заказ».
  /// [repeatOfId] — список открыт из прошлого заказа: те же строки дают те же товары.
  Future<OrderView> sendList({
    String? text,
    String? comment,
    List<String> photos = const [],
    String? name,
    String? phone,
    String? addressId,
    String? address,
    String? landmark,
    double? lat,
    double? lng,
    String? addToOrderId,
    String? repeatOfId,
    bool newOrder = false,
    String? voicePath,
    int? voiceDuration,
  }) async {
    final form = FormData();
    if (text != null && text.trim().isNotEmpty) form.fields.add(MapEntry('text', text.trim()));
    if (comment != null && comment.trim().isNotEmpty) form.fields.add(MapEntry('comment', comment.trim()));
    if (name != null && name.trim().isNotEmpty) form.fields.add(MapEntry('name', name.trim()));
    if (phone != null && phone.trim().isNotEmpty) form.fields.add(MapEntry('phone', phone.trim()));
    if (addressId != null && addressId.trim().isNotEmpty) {
      form.fields.add(MapEntry('addressId', addressId.trim()));
    } else {
      if (address != null && address.trim().isNotEmpty) form.fields.add(MapEntry('address', address.trim()));
      if (landmark != null && landmark.trim().isNotEmpty) form.fields.add(MapEntry('landmark', landmark.trim()));
      if (lat != null && lng != null && !(lat == 0 && lng == 0)) {
        form.fields.add(MapEntry('lat', lat.toString()));
        form.fields.add(MapEntry('lng', lng.toString()));
      }
    }
    if (addToOrderId != null) form.fields.add(MapEntry('addToOrderId', addToOrderId));
    if (newOrder) form.fields.add(const MapEntry('newOrder', 'true'));
    if (repeatOfId != null) form.fields.add(MapEntry('repeatOfId', repeatOfId));
    form.fields.add(MapEntry('lang', _api.lang));
    if (voicePath != null && voicePath.isNotEmpty) {
      form.files.add(MapEntry('voice', await audioPart(voicePath)));
      if (voiceDuration != null) form.fields.add(MapEntry('voiceDuration', '$voiceDuration'));
    }
    await addPhotos(form, photos);
    return _order(await _api.post('/lists', body: form, requireSession: true));
  }

  // ------------------------------------------------------------- selections

  /// GET /selections/{token} — OrderView + isOwner, knownPhone, savedAddresses.
  Future<OrderView> selection(String token) async => _order(await _api.get('/selections/${Uri.encodeComponent(token)}', query: _lang));

  /// Ответ — на языке приложения: без `lang` названия после правки стали бы на языке заказа.
  Future<OrderView> _patchItem(String token, String itemId, Map<String, dynamic> body) async =>
      _order(await _api.patch('/selections/${Uri.encodeComponent(token)}/items/${Uri.encodeComponent(itemId)}', body: body, query: _lang));

  Future<OrderView> setItemQty(String token, String itemId, double quantity) =>
      _patchItem(token, itemId, {'type': 'qty', 'quantity': quantity});

  Future<OrderView> removeItem(String token, String itemId) => _patchItem(token, itemId, {'type': 'remove'});

  Future<OrderView> restoreItem(String token, String itemId) => _patchItem(token, itemId, {'type': 'restore'});

  Future<OrderView> replaceItem(String token, String itemId, String productId) =>
      _patchItem(token, itemId, {'type': 'replace', 'productId': productId});

  /// POST /selections/{token}/items — добавить товар из каталога.
  Future<OrderView> addItem(String token, String productId, {double? quantity}) async =>
      _order(await _api.post('/selections/${Uri.encodeComponent(token)}/items', body: {'productId': productId, 'quantity': ?quantity}, query: _lang));

  /// POST /selections/{token}/ask — товара нет в каталоге: просим оператора найти его, заказ возвращается к нему.
  Future<OrderView> askOperator(String token, String text) async =>
      _order(await _api.post('/selections/${Uri.encodeComponent(token)}/ask', body: {'text': text}, query: _lang));

  /// POST /selections/{token}/confirm (ТЗ v2, часть 2: без SMS-кода; все поля необязательны).
  /// `addressId` — сохранённый адрес клиента (текст, ориентир, точка); иначе `address` + `landmark?`.
  /// 409 → [PricesChangedException].
  Future<OrderView> confirmSelection(
    String token, {
    String? name,
    String? addressId,
    String? address,
    String? landmark,
    String? phone,
    String? phone2,
    String? comment,
    double? lat,
    double? lng,
  }) async {
    try {
      return _order(
        await _api.post(
          '/selections/${Uri.encodeComponent(token)}/confirm',
          query: _lang,
          body: {
            if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
            if (addressId != null && addressId.trim().isNotEmpty)
              'addressId': addressId.trim()
            else ...{
              if (address != null && address.trim().isNotEmpty) 'address': address.trim(),
              if (landmark != null && landmark.trim().isNotEmpty) 'landmark': landmark.trim(),
              if (lat != null && lng != null) ...{'lat': lat, 'lng': lng},
            },
            if (phone != null && phone.replaceAll(RegExp(r'\D'), '').length > 3) 'phone': phone.trim(),
            if (phone2 != null && phone2.replaceAll(RegExp(r'\D'), '').length > 3) 'phone2': phone2.trim(),
            if (comment != null && comment.trim().isNotEmpty) 'comment': comment.trim(),
          },
        ),
      );
    } on ApiException catch (e) {
      throw _pricesChanged(e) ?? e;
    }
  }

  static PricesChangedException? _pricesChanged(ApiException e) {
    if (e.status != 409 || !(e.pricesChanged || e.data?['changes'] is List)) return null;
    final order = asMapOrNull(e.data?['order']);
    return PricesChangedException(
      e.status,
      e.message,
      code: e.code,
      data: e.data,
      changes: asList(e.data?['changes'], PriceChange.fromJson),
      order: order == null ? null : OrderView.fromJson(order),
    );
  }

  /// POST /selections/{token}/extra — ответ на новую сумму: «Добавить» или «Не добавлять».
  /// [total] — сумма заказа после ответа, как на экране: по ней сервер узнаёт второе нажатие. 409 → [PricesChangedException].
  Future<OrderView> answerExtra(String token, {required bool confirm, required double total}) async {
    try {
      return _order(
        await _api.post(
          '/selections/${Uri.encodeComponent(token)}/extra',
          body: {'action': confirm ? 'confirm' : 'decline', 'total': total},
          query: _lang,
        ),
      );
    } on ApiException catch (e) {
      throw _pricesChanged(e) ?? e;
    }
  }

  /// POST /selections/{token}/cancel.
  Future<OrderView> cancelSelection(String token, {String? reason}) async =>
      _order(await _api.post('/selections/${Uri.encodeComponent(token)}/cancel', body: {'reason': ?reason}, query: _lang));

  // ----------------------------------------------------------------- orders

  /// GET /orders?page= (20 на страницу).
  Future<OrderListPage> orders({int page = 1}) async =>
      OrderListPage.fromJson(asMap(await _api.get('/orders', query: {'page': page, ..._lang}, requireSession: true)));

  /// GET /orders/open — недоставленный заказ, к которому можно добавить товары; null — спрашивать не о чем.
  Future<OpenOrder?> openOrder() async {
    final o = asMapOrNull(asMap(await _api.get('/orders/open', requireSession: true))['order']);
    return o == null ? null : OpenOrder.fromJson(o);
  }

  /// GET /orders/{id}.
  Future<OrderView> order(String id) async =>
      _order(await _api.get('/orders/${Uri.encodeComponent(id)}', query: _lang, requireSession: true));

  /// POST /orders/{id}/cancel (409 если уже у курьера).
  Future<OrderView> cancelOrder(String id, {String? reason}) async =>
      _order(await _api.post('/orders/${Uri.encodeComponent(id)}/cancel', body: {'reason': ?reason}, query: _lang));

  /// GET /orders/{id}/lines — «Повторить»: товары прошлого заказа строками для списка. Заказ не создаётся.
  Future<RepeatLines> repeatLines(String id) async =>
      RepeatLines.fromJson(asMap(await _api.get('/orders/${Uri.encodeComponent(id)}/lines', query: _lang, requireSession: true)));

  /// POST /orders/cart — заказ из корзины (серверная корзина очищается). С [addToOrderId] товары уходят в прежний заказ;
  /// ждал подтверждения и цены известны — он остаётся у клиента (`AWAITING_CLIENT`).
  Future<OrderView> orderFromCart(
    List<CartItemInput> items, {
    String? name,
    String? phone,
    String? addressId,
    String? address,
    String? landmark,
    double? lat,
    double? lng,
    String? comment,
    String? addToOrderId,
    bool newOrder = false,
  }) async => _order(
    await _api.post(
      '/orders/cart',
      requireSession: true,
      body: {
        'items': items.map((i) => i.toJson()).toList(),
        'addToOrderId': ?addToOrderId,
        if (newOrder) 'newOrder': true,
        if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        if (addressId != null && addressId.trim().isNotEmpty)
          'addressId': addressId.trim()
        else ...{
          if (address != null && address.trim().isNotEmpty) 'address': address.trim(),
          if (landmark != null && landmark.trim().isNotEmpty) 'landmark': landmark.trim(),
          if (lat != null && lng != null && !(lat == 0 && lng == 0)) ...{'lat': lat, 'lng': lng},
        },
        if (comment != null && comment.trim().isNotEmpty) 'comment': comment.trim(),
        'lang': _api.lang,
      },
    ),
  );
}

final listsRepoProvider = Provider<ListsRepo>((ref) => ListsRepo(ref.watch(apiClientProvider)));
