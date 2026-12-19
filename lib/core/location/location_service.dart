import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

/// Координаты точки на карте.
class GeoPoint {
  const GeoPoint({required this.lat, required this.lng});

  final double lat;
  final double lng;

  bool get isValid => !(lat == 0 && lng == 0) && lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180;
}

enum GeoError { denied, unsupported, failed }

class GeoResult {
  const GeoResult.ok(this.point) : error = null;
  const GeoResult.err(this.error) : point = null;

  final GeoPoint? point;
  final GeoError? error;

  bool get isOk => point != null;
}

/// Сервис определения геолокации. Подменяется в тестах через [locationServiceProvider].
class LocationService {
  const LocationService();

  Future<GeoResult> getCurrentPosition() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return const GeoResult.err(GeoError.unsupported);

      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        return const GeoResult.err(GeoError.denied);
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      final pt = GeoPoint(lat: pos.latitude, lng: pos.longitude);
      if (!pt.isValid) return const GeoResult.err(GeoError.failed);
      return GeoResult.ok(pt);
    } on MissingPluginException {
      return const GeoResult.err(GeoError.unsupported);
    } on PermissionDeniedException {
      return const GeoResult.err(GeoError.denied);
    } catch (_) {
      return const GeoResult.err(GeoError.failed);
    }
  }
}

final locationServiceProvider = Provider<LocationService>((ref) => const LocationService());
