import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/place_selection.dart';

class PlacesException implements Exception {
  const PlacesException(this.message);
  final String message;
  @override
  String toString() => 'PlacesException: $message';
}

abstract class PlacesRepository {
  /// Google requires its logo next to suggestions that aren't shown on a map.
  bool get requiresGoogleAttribution;

  /// South African suggestions for [input]. Throws [PlacesException].
  Future<List<PlaceSuggestion>> suggest(String input);

  /// Looks up the coordinates of a picked suggestion. Throws [PlacesException].
  Future<PlaceSelection> select(PlaceSuggestion suggestion);

  /// The nearest address to a spot (for "use my location"), or null if none
  /// could be found. Never throws.
  Future<PlaceSelection?> nearest(double lat, double lng);
}

/// Google Places API (New) over HTTPS.
///
/// The key is restricted in Google Cloud to this app. For a web-service call
/// Google checks that restriction from request headers: the package name and
/// signing-certificate SHA-1 on Android, the bundle id on iOS. They're sent on
/// every request, so a copy of the key lifted from the app is useless elsewhere.
class GooglePlacesRepository implements PlacesRepository {
  GooglePlacesRepository({
    required this.apiKey,
    this.androidPackage = 'com.erundz.erundz',
    this.androidCertSha1 = '',
    this.iosBundleId = 'com.erundz.erundz',
    http.Client? client,
    TargetPlatform? platform,
  }) : _client = client ?? http.Client(),
       _platform = platform ?? defaultTargetPlatform;

  final String apiKey;
  final String androidPackage;

  /// SHA-1 of the certificate the APK is signed with (debug and release differ).
  final String androidCertSha1;
  final String iosBundleId;
  final http.Client _client;
  final TargetPlatform _platform;

  static const _timeout = Duration(seconds: 8);

  // Johannesburg: results near here rank first. It biases, it doesn't
  // restrict, so Pretoria and the rest of South Africa still show up.
  static const _joburgLat = -26.2041;
  static const _joburgLng = 28.0473;
  static const _joburgRadiusMeters = 50000.0;

  // One token covers a run of keystrokes plus the place lookup that ends it, so
  // Google bills them as a single session.
  String _sessionToken = _newToken();

  static String _newToken() {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40; // version 4
    b[8] = (b[8] & 0x3f) | 0x80;
    String h(int i) => b[i].toRadixString(16).padLeft(2, '0');
    return '${h(0)}${h(1)}${h(2)}${h(3)}-${h(4)}${h(5)}-${h(6)}${h(7)}-'
        '${h(8)}${h(9)}-${h(10)}${h(11)}${h(12)}${h(13)}${h(14)}${h(15)}';
  }

  @override
  bool get requiresGoogleAttribution => true;

  Map<String, String> _headers({String? fieldMask}) => {
    'Content-Type': 'application/json',
    'X-Goog-Api-Key': apiKey,
    'X-Goog-FieldMask': ?fieldMask,
    if (_platform == TargetPlatform.android && androidCertSha1.isNotEmpty) ...{
      'X-Android-Package': androidPackage,
      'X-Android-Cert': androidCertSha1.replaceAll(':', '').toUpperCase(),
    },
    if (_platform == TargetPlatform.iOS) 'X-Ios-Bundle-Identifier': iosBundleId,
  };

  @override
  Future<List<PlaceSuggestion>> suggest(String input) async {
    final json = await _send(
      () => _client.post(
        Uri.https('places.googleapis.com', '/v1/places:autocomplete'),
        headers: _headers(),
        body: jsonEncode({
          'input': input,
          'includedRegionCodes': ['za'],
          'sessionToken': _sessionToken,
          'locationBias': {
            'circle': {
              'center': {'latitude': _joburgLat, 'longitude': _joburgLng},
              'radius': _joburgRadiusMeters,
            },
          },
        }),
      ),
    );

    final suggestions = json['suggestions'];
    if (suggestions is! List) return const []; // no matches: Google sends {}
    final out = <PlaceSuggestion>[];
    for (final s in suggestions) {
      final p = s is Map ? s['placePrediction'] : null;
      if (p is! Map) continue; // query predictions aren't places
      final id = p['placeId'];
      final full = (p['text'] as Map?)?['text'];
      if (id is! String || full is! String) continue;
      final format = p['structuredFormat'] as Map?;
      final main = (format?['mainText'] as Map?)?['text'];
      final secondary = (format?['secondaryText'] as Map?)?['text'];
      out.add(
        PlaceSuggestion(
          placeId: id,
          primary: main is String ? main : full,
          secondary: secondary is String ? secondary : '',
          fullText: full,
        ),
      );
    }
    return out;
  }

  @override
  Future<PlaceSelection> select(PlaceSuggestion suggestion) async {
    final token = _sessionToken;
    final json = await _send(
      () => _client.get(
        Uri.https(
          'places.googleapis.com',
          '/v1/places/${Uri.encodeComponent(suggestion.placeId)}',
          {'sessionToken': token},
        ),
        headers: _headers(fieldMask: 'location'),
      ),
    );
    _sessionToken = _newToken(); // the lookup ends the billing session

    final location = json['location'];
    final lat = location is Map ? location['latitude'] : null;
    final lng = location is Map ? location['longitude'] : null;
    if (lat is! num || lng is! num) {
      throw const PlacesException('No coordinates for place');
    }
    return PlaceSelection(
      placeId: suggestion.placeId,
      address: suggestion.fullText,
      lat: lat.toDouble(),
      lng: lng.toDouble(),
    );
  }

  @override
  Future<PlaceSelection?> nearest(double lat, double lng) async {
    try {
      final json = await _send(
        () => _client.post(
          Uri.https('places.googleapis.com', '/v1/places:searchNearby'),
          headers: _headers(fieldMask: 'places.id,places.formattedAddress'),
          body: jsonEncode({
            'maxResultCount': 1,
            'rankPreference': 'DISTANCE',
            'locationRestriction': {
              'circle': {
                'center': {'latitude': lat, 'longitude': lng},
                'radius': 150.0,
              },
            },
          }),
        ),
      );
      final places = json['places'];
      final first = places is List && places.isNotEmpty ? places.first : null;
      final id = first is Map ? first['id'] : null;
      final address = first is Map ? first['formattedAddress'] : null;
      if (id is! String || address is! String) return null;
      // The pin stays where the phone is, not where the nearest shop is.
      return PlaceSelection(placeId: id, address: address, lat: lat, lng: lng);
    } on PlacesException {
      return null;
    }
  }

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() call,
  ) async {
    final http.Response res;
    try {
      res = await call().timeout(_timeout);
    } catch (e) {
      throw PlacesException('network: $e');
    }
    Object? body;
    try {
      body = jsonDecode(res.body);
    } catch (_) {
      body = null;
    }
    if (res.statusCode != 200 || body is! Map<String, dynamic>) {
      final error = body is Map ? body['error'] : null;
      final status = error is Map ? error['status'] : null;
      throw PlacesException('HTTP ${res.statusCode} ${status ?? ''}'.trim());
    }
    return body;
  }
}

/// Used when the app was built without a Google key: every lookup fails, so
/// the address field falls back to plain text.
class UnavailablePlacesRepository implements PlacesRepository {
  const UnavailablePlacesRepository();

  @override
  bool get requiresGoogleAttribution => false;

  @override
  Future<List<PlaceSuggestion>> suggest(String input) =>
      Future.error(const PlacesException('No Google Maps key in this build'));

  @override
  Future<PlaceSelection> select(PlaceSuggestion suggestion) =>
      Future.error(const PlacesException('No Google Maps key in this build'));

  @override
  Future<PlaceSelection?> nearest(double lat, double lng) async => null;
}
