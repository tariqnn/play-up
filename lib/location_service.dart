import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n.dart' show AppLang;
import 'near.dart';

class AppLocation {
  const AppLocation({
    required this.latitude,
    required this.longitude,
    required this.label,
    this.fromDevice = false,
    this.rough = false,
  });
  final double latitude;
  final double longitude;
  final String label;

  /// Read from the phone, not typed in.
  final bool fromDevice;

  /// The phone only shares an area of a kilometre or more.
  final bool rough;

  double kmTo(double lat, double lon) =>
      kmBetween(latitude, longitude, lat, lon);
}

/// Why the phone did not give its place, in words for the player.
class LocationProblem implements Exception {
  const LocationProblem(this.message, {this.settings});
  final String message;

  /// Opens the phone's settings when only those can solve it.
  final Future<bool> Function()? settings;
  @override
  String toString() => message;
}

class LocationService with WidgetsBindingObserver {
  LocationService._();
  static final instance = LocationService._();
  final current = ValueNotifier<AppLocation?>(null);
  final loading = ValueNotifier<bool>(false);
  DateTime _read = DateTime.fromMillisecondsSinceEpoch(0);

  /// When the phone itself measured the last place it gave.
  DateTime? _taken;

  /// When the phone gave the place that is kept now.
  DateTime? _kept;
  bool _watching = false;

  Future<AppLocation?> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble('location_latitude');
    final lng = prefs.getDouble('location_longitude');
    final label = prefs.getString('location_label');
    final fromDevice = prefs.getBool('location_from_device') ?? false;
    final readAt = prefs.getInt('location_read_at');
    if (readAt != null) _kept = DateTime.fromMillisecondsSinceEpoch(readAt);
    // Yesterday's place would show yesterday's distances. Without a new one
    // the app says where a court is, not how far.
    if (realPlace(lat, lng) &&
        label != null &&
        !placeIsOld(
          fromDevice: fromDevice,
          readAt: _kept,
          now: DateTime.now(),
        )) {
      current.value = AppLocation(
        latitude: lat!,
        longitude: lng!,
        label: label,
        fromDevice: fromDevice,
      );
    }
    if (!_watching) {
      _watching = true;
      WidgetsBinding.instance.addObserver(this);
    }
    await refreshQuietly();
    return current.value;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refreshQuietly());
  }

  /// Keeps distances true as I move. Only when I have already allowed it and
  /// did not choose an area myself: opening the app never asks for anything,
  /// and nothing is sent to the address service.
  Future<void> refreshQuietly() async {
    _forgetOld();
    final old = current.value;
    if (old != null && !old.fromDevice) return;
    if (DateTime.now().difference(_read) < const Duration(minutes: 2)) return;
    try {
      final allowed = await Geolocator.checkPermission();
      if (allowed != LocationPermission.always &&
          allowed != LocationPermission.whileInUse) {
        return;
      }
      if (!await Geolocator.isLocationServiceEnabled()) return;
      final position = await _position();
      // An area chosen meanwhile wins.
      if (current.value != null && !current.value!.fromDevice) return;
      final moved = old == null
          ? double.infinity
          : old.kmTo(position.latitude, position.longitude);
      await _keep(
        AppLocation(
          latitude: position.latitude,
          longitude: position.longitude,
          label: moved < 3 ? old!.label : 'Where you are now',
          fromDevice: true,
          rough: position.accuracy > 1000,
        ),
      );
    } catch (error) {
      debugPrint('No new place: $error');
    }
  }

  void _forgetOld() {
    final place = current.value;
    if (place != null &&
        placeIsOld(
          fromDevice: place.fromDevice,
          readAt: _kept,
          now: DateTime.now(),
        )) {
      current.value = null;
    }
  }

  /// [asked] is true when someone pressed a button and waits for the answer.
  Future<Position> _position({bool asked = false}) async {
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    // The phone's own location first: Google's would put its own question
    // about accuracy on the screen, again and again when it is refused.
    Future<Position> read({required bool phone}) =>
        Geolocator.getCurrentPosition(
          locationSettings: android
              ? AndroidSettings(
                  accuracy: LocationAccuracy.high,
                  forceLocationManager: phone,
                  timeLimit: const Duration(seconds: 10),
                )
              : const LocationSettings(
                  accuracy: LocationAccuracy.high,
                  timeLimit: Duration(seconds: 12),
                ),
        );
    Position position;
    try {
      position = await read(phone: true);
    } catch (_) {
      // Indoors the satellites can take too long; a recent place is fine.
      final last = await Geolocator.getLastKnownPosition(
        forceAndroidLocationManager: android,
      ).catchError((_) => null);
      if (last != null &&
          DateTime.now().difference(last.timestamp) <
              const Duration(minutes: 30)) {
        position = last;
      } else if (asked && android) {
        position = await read(phone: false);
      } else if (!android) {
        // Indoors: Wi-Fi and phone masts are quick and good enough.
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 8),
          ),
        );
      } else {
        rethrow;
      }
    }
    if (!realPlace(position.latitude, position.longitude)) {
      throw StateError('The phone gave an empty place.');
    }
    _read = DateTime.now();
    _taken = position.timestamp;
    return position;
  }

  /// Asks for the phone's place. Throws a [LocationProblem] that says what to
  /// do when it cannot be read.
  Future<AppLocation> useCurrentLocation() async {
    loading.value = true;
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        throw const LocationProblem(
          'PlayUp may not use your location. Allow it in your phone settings, or choose your area below.',
          settings: Geolocator.openAppSettings,
        );
      }
      if (permission == LocationPermission.denied) {
        throw const LocationProblem(
          'Without your location we cannot show distances. You can also choose your area below.',
        );
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const LocationProblem(
          'Location is switched off on your phone. Turn it on and try again.',
          settings: Geolocator.openLocationSettings,
        );
      }
      final position = await _position(asked: true);
      final value = AppLocation(
        latitude: position.latitude,
        longitude: position.longitude,
        label: await _nameOf(position.latitude, position.longitude),
        fromDevice: true,
        rough: position.accuracy > 1000,
      );
      await _keep(value);
      return value;
    } on LocationProblem {
      rethrow;
    } catch (error) {
      debugPrint('Location failed: $error');
      throw const LocationProblem(
        'Your phone did not find you. Try again near a window, or choose your area below.',
      );
    } finally {
      loading.value = false;
    }
  }

  Future<void> setManual(AppLocation value) => _keep(value);

  Future<void> _keep(AppLocation value) async {
    _kept = value.fromDevice ? _taken ?? DateTime.now() : null;
    current.value = value;
    final prefs = await SharedPreferences.getInstance();
    if (_kept == null) {
      await prefs.remove('location_read_at');
    } else {
      await prefs.setInt('location_read_at', _kept!.millisecondsSinceEpoch);
    }
    await prefs.setDouble('location_latitude', value.latitude);
    await prefs.setDouble('location_longitude', value.longitude);
    await prefs.setString('location_label', value.label);
    await prefs.setBool('location_from_device', value.fromDevice);
  }

  Map<String, String> get _headers => {
    'User-Agent': 'PlayUp/2.1 (+https://play-up.fit/contact)',
    'Accept-Language': AppLang.code.value,
  };

  Future<List<AppLocation>> search(String query) async {
    if (query.trim().length < 3) return const [];
    // Jordan first: "Khalda" is also a village in India.
    final near = await _search(query, country: 'jo');
    return near.isNotEmpty ? near : _search(query);
  }

  Future<List<AppLocation>> _search(String query, {String? country}) async {
    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'format': 'jsonv2',
      'q': query.trim(),
      'countrycodes': ?country,
      'limit': '6',
      'addressdetails': '1',
      'accept-language': AppLang.code.value,
    });
    final http.Response response;
    try {
      response = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      throw const LocationProblem(
        'The search did not answer. Check your connection and try again.',
      );
    }
    if (response.statusCode != 200) {
      throw const LocationProblem(
        'The search did not answer. Check your connection and try again.',
      );
    }
    final rows = jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;
    return [
      for (final row in rows.whereType<Map<String, dynamic>>())
        if (realPlace(
          double.tryParse('${row['lat']}'),
          double.tryParse('${row['lon']}'),
        ))
          AppLocation(
            latitude: double.parse('${row['lat']}'),
            longitude: double.parse('${row['lon']}'),
            label: row['display_name']?.toString() ?? query.trim(),
          ),
    ];
  }

  Future<String> _nameOf(double latitude, double longitude) async {
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'format': 'jsonv2',
        'lat': '$latitude',
        'lon': '$longitude',
        'zoom': '14',
        'accept-language': AppLang.code.value,
      });
      final response = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final data =
            jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        final name = placeName(data['address']);
        if (name.isNotEmpty) return name;
      }
    } catch (_) {
      // The distances work without a name.
    }
    return 'Where you are now';
  }
}

/// "Khalda, Amman": the neighbourhood and the city, as people say it.
String placeName(Object? address) {
  if (address is! Map) return '';
  String? first(List<String> keys) => keys
      .map((key) => address[key]?.toString().trim())
      .where((value) => value != null && value.isNotEmpty)
      .firstOrNull;
  final area = first(const ['suburb', 'neighbourhood', 'quarter']);
  final city = first(const ['city', 'town', 'village', 'county', 'state']);
  return [
    area,
    city,
    if (area == null || city == null) first(const ['country']),
  ].whereType<String>().toSet().take(2).join(', ');
}
