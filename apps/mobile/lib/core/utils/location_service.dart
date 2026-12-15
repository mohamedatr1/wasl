import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:geolocator/geolocator.dart';

import '../config/app_config.dart';
import '../models/market_models.dart';

class LocationServiceException implements Exception {
  const LocationServiceException(this.code);
  final String code;

  @override
  String toString() => 'LocationServiceException($code)';
}

class CurrentLocation {
  const CurrentLocation({
    required this.lat,
    required this.lng,
    this.commune,
    this.wilayaEntry,
  });

  final double lat;
  final double lng;
  final String? commune;

  /// Matching `kWilayas` entry ('16 – Alger') when reverse geocoding
  /// produced a recognizable administrative area.
  final String? wilayaEntry;
}

String? _matchWilaya(String? adminArea) {
  if (adminArea == null || adminArea.trim().isEmpty) return null;
  final String needle = adminArea.trim().toLowerCase();
  for (final String entry in kWilayas) {
    final String name = wilayaNameOf(entry).toLowerCase();
    if (name == needle || name.contains(needle) || needle.contains(name)) {
      return entry;
    }
  }
  return null;
}

/// Fetches the device position (medium accuracy) and reverse-geocodes it
/// best-effort. Throws [LocationServiceException] with codes:
/// `service_disabled`, `permission_denied`,
/// `permission_denied_forever`, `failed`.
Future<CurrentLocation> fetchCurrentLocation() async {
  final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
  if (!serviceEnabled) {
    throw const LocationServiceException('service_disabled');
  }
  LocationPermission permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied) {
    throw const LocationServiceException('permission_denied');
  }
  if (permission == LocationPermission.deniedForever) {
    throw const LocationServiceException('permission_denied_forever');
  }
  final Position position;
  try {
    position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.medium,
    );
  } catch (_) {
    throw const LocationServiceException('failed');
  }

  String? commune;
  String? wilayaEntry;
  try {
    final List<geocoding.Placemark> places =
        await geocoding.placemarkFromCoordinates(
      position.latitude,
      position.longitude,
    );
    if (places.isNotEmpty) {
      final geocoding.Placemark p = places.first;
      commune = (p.locality != null && p.locality!.isNotEmpty)
          ? p.locality
          : p.subLocality;
      wilayaEntry = _matchWilaya(p.administrativeArea);
    }
  } catch (_) {
    // Reverse geocoding is best-effort; lat/lng alone still help the user.
  }
  return CurrentLocation(
    lat: position.latitude,
    lng: position.longitude,
    commune: commune,
    wilayaEntry: wilayaEntry,
  );
}
