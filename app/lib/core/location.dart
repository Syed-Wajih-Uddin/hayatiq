import 'dart:async';

import 'package:geolocator/geolocator.dart';

import 'api.dart';

class LocationHelper {
  /// Current GPS position. In an emergency it falls back to the last known position if GPS is slow.
  static Future<Position> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw ApiException(
        'Please turn on Location (GPS) on your phone.',
        code: 'LOCATION_OFF',
      );
    }
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied)
      p = await Geolocator.requestPermission();
    if (p == LocationPermission.denied ||
        p == LocationPermission.deniedForever) {
      throw ApiException(
        'Location permission is needed to find help near you. Enable it in phone settings.',
        code: 'LOCATION_DENIED',
      );
    }
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } on TimeoutException {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) return last;
      throw ApiException(
        'Could not get your location. Move to an open area and try again.',
        code: 'LOCATION_TIMEOUT',
      );
    }
  }
}
