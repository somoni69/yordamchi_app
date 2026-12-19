import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../models/json.dart';
import '../models/service_request.dart';
import 'multipart.dart';

/// Заявки разделов-услуг и «Помощи с адресом» (`POST /requests`, `GET /requests`, `GET /requests/:id`, `POST /requests/:id/cancel`, `POST /requests/:id/reply`).
class RequestsRepo {
  RequestsRepo(this._api);

  final ApiClient _api;

  Map<String, dynamic> get _lang => {'lang': _api.lang};

  /// Создать заявку (multipart): поля формы и фото (услуги — до 5, помощь с адресом — до 3). Без SMS.
  Future<ServiceRequest> create({
    required String section,
    String? categoryId,
    AddressKind? addressKind,
    String? destination,
    String description = '',
    String? address,
    String? landmark,
    double? lat,
    double? lng,
    String? preferredTime,
    required String name,
    required String phone,
    List<String> photos = const [],
  }) async {
    final form = FormData();
    form.fields.add(MapEntry('section', section));
    if (categoryId != null && categoryId.isNotEmpty) form.fields.add(MapEntry('categoryId', categoryId));
    if (addressKind != null) form.fields.add(MapEntry('addressKind', addressKind.api));
    if (destination != null && destination.trim().isNotEmpty) form.fields.add(MapEntry('destination', destination.trim()));
    if (description.trim().isNotEmpty) form.fields.add(MapEntry('description', description.trim()));
    if (address != null && address.trim().isNotEmpty) form.fields.add(MapEntry('address', address.trim()));
    if (landmark != null && landmark.trim().isNotEmpty) form.fields.add(MapEntry('landmark', landmark.trim()));
    if (lat != null && lng != null) {
      form.fields.add(MapEntry('lat', lat.toString()));
      form.fields.add(MapEntry('lng', lng.toString()));
    }
    if (preferredTime != null && preferredTime.trim().isNotEmpty) {
      form.fields.add(MapEntry('preferredTime', preferredTime.trim()));
    }
    form.fields.add(MapEntry('name', name.trim()));
    form.fields.add(MapEntry('phone', phone));
    form.fields.add(MapEntry('lang', _api.lang));
    await addPhotos(form, photos);
    return ServiceRequest.fromJson(asMap(await _api.post('/requests', body: form, requireSession: true)));
  }

  /// GET /requests?page= (список заявок покупателя).
  Future<RequestListPage> list({int page = 1}) async =>
      RequestListPage.fromJson(asMap(await _api.get('/requests', query: {'page': page, ..._lang}, requireSession: true)));

  /// GET /requests/{id}.
  Future<ServiceRequest> get(String id) async =>
      ServiceRequest.fromJson(asMap(await _api.get('/requests/${Uri.encodeComponent(id)}', query: _lang, requireSession: true)));

  /// POST /requests/{id}/cancel (409 если мастер уже назначен / адрес уже отправлен).
  Future<ServiceRequest> cancel(String id, {String? reason}) async => ServiceRequest.fromJson(
    asMap(
      await _api.post(
        '/requests/${Uri.encodeComponent(id)}/cancel',
        body: {'reason': ?reason},
        requireSession: true,
      ),
    ),
  );

  /// POST /requests/{id}/reply — «Нужна ещё помощь» (заявка «Помощь с адресом» снова «В работе»).
  Future<ServiceRequest> reply(String id, {required String text, double? lat, double? lng}) async => ServiceRequest.fromJson(
    asMap(
      await _api.post(
        '/requests/${Uri.encodeComponent(id)}/reply',
        body: {
          'text': text.trim(),
          if (lat != null && lng != null) ...{'lat': lat, 'lng': lng},
        },
        requireSession: true,
      ),
    ),
  );
}

final requestsRepoProvider = Provider<RequestsRepo>((ref) => RequestsRepo(ref.watch(apiClientProvider)));
