import 'dart:convert';

import 'package:erundz/data/places_repository.dart';
import 'package:erundz/models/place_selection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _autocompleteJson = {
  'suggestions': [
    {
      'placePrediction': {
        'placeId': 'abc123',
        'text': {'text': 'Cosmo City, Randburg, South Africa'},
        'structuredFormat': {
          'mainText': {'text': 'Cosmo City'},
          'secondaryText': {'text': 'Randburg, South Africa'},
        },
      },
    },
    // Google can also return search-term suggestions; they aren't places.
    {
      'queryPrediction': {
        'text': {'text': 'cosmo city shops'},
      },
    },
  ],
};

GooglePlacesRepository _repo(
  MockClient client, {
  TargetPlatform platform = TargetPlatform.android,
  String sha1 = 'AE0B66ED46C4FEDD588371C0DAEB72A3D381F503',
}) => GooglePlacesRepository(
  apiKey: 'AIza-test-key',
  androidCertSha1: sha1,
  client: client,
  platform: platform,
);

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  test('autocomplete asks for South Africa and parses places only', () async {
    late http.Request seen;
    final repo = _repo(
      MockClient((req) async {
        seen = req;
        return _json(_autocompleteJson);
      }),
    );

    final results = await repo.suggest('Cosmo');

    expect(seen.method, 'POST');
    expect(seen.url.host, 'places.googleapis.com');
    expect(seen.url.path, '/v1/places:autocomplete');
    final body = jsonDecode(seen.body) as Map<String, dynamic>;
    expect(body['input'], 'Cosmo');
    expect(body['includedRegionCodes'], ['za']);
    expect(body['locationBias'], isNotNull);
    expect(body['sessionToken'], isA<String>());

    expect(results, hasLength(1), reason: 'query predictions are skipped');
    expect(results.single.placeId, 'abc123');
    expect(results.single.primary, 'Cosmo City');
    expect(results.single.secondary, 'Randburg, South Africa');
    expect(results.single.fullText, 'Cosmo City, Randburg, South Africa');
  });

  group('app restriction headers', () {
    Future<Map<String, String>> headersFor(
      TargetPlatform platform, {
      String sha1 = 'AE0B66ED46C4FEDD588371C0DAEB72A3D381F503',
    }) async {
      late Map<String, String> headers;
      await _repo(
        MockClient((req) async {
          headers = req.headers;
          return _json(<String, Object>{});
        }),
        platform: platform,
        sha1: sha1,
      ).suggest('abc');
      return headers;
    }

    test('Android sends package and certificate', () async {
      final h = await headersFor(TargetPlatform.android);
      expect(h['X-Goog-Api-Key'], 'AIza-test-key');
      expect(h['X-Android-Package'], 'com.erundz.erundz');
      expect(h['X-Android-Cert'], 'AE0B66ED46C4FEDD588371C0DAEB72A3D381F503');
      expect(h.containsKey('X-Ios-Bundle-Identifier'), isFalse);
    });

    test('certificate is normalised (colons, case)', () async {
      final h = await headersFor(
        TargetPlatform.android,
        sha1: 'ae:0b:66:ed:46:c4:fe:dd:58:83:71:c0:da:eb:72:a3:d3:81:f5:03',
      );
      expect(h['X-Android-Cert'], 'AE0B66ED46C4FEDD588371C0DAEB72A3D381F503');
    });

    test('iOS sends the bundle id', () async {
      final h = await headersFor(TargetPlatform.iOS);
      expect(h['X-Ios-Bundle-Identifier'], 'com.erundz.erundz');
      expect(h.containsKey('X-Android-Package'), isFalse);
    });
  });

  test('no matches comes back as an empty list', () async {
    final repo = _repo(MockClient((_) async => _json(<String, Object>{})));
    expect(await repo.suggest('zzzz'), isEmpty);
  });

  test(
    'place lookup returns coordinates, and ends the billing session',
    () async {
      final requests = <http.Request>[];
      final repo = _repo(
        MockClient((req) async {
          requests.add(req);
          if (req.method == 'POST') return _json(_autocompleteJson);
          return _json({
            'location': {'latitude': -25.9406, 'longitude': 27.9686},
          });
        }),
      );

      final suggestions = await repo.suggest('Cosmo');
      await repo.suggest('Cosmo C');
      final place = await repo.select(suggestions.single);
      await repo.suggest('Sandton');

      expect(place.lat, -25.9406);
      expect(place.lng, 27.9686);
      expect(place.address, 'Cosmo City, Randburg, South Africa');

      final details = requests[2];
      expect(details.method, 'GET');
      expect(details.url.path, '/v1/places/abc123');
      expect(details.headers['X-Goog-FieldMask'], 'location');

      String token(http.Request r) => r.method == 'POST'
          ? (jsonDecode(r.body) as Map)['sessionToken'] as String
          : r.url.queryParameters['sessionToken']!;
      expect(token(requests[1]), token(requests[0]), reason: 'same search');
      expect(
        token(requests[2]),
        token(requests[0]),
        reason: 'lookup closes it',
      );
      expect(
        token(requests[3]),
        isNot(token(requests[0])),
        reason: 'new search',
      );
    },
  );

  group('failures become PlacesException', () {
    test('API not enabled / key rejected', () async {
      final repo = _repo(
        MockClient(
          (_) async => _json({
            'error': {'status': 'PERMISSION_DENIED', 'message': 'disabled'},
          }, 403),
        ),
      );
      await expectLater(
        repo.suggest('abc'),
        throwsA(
          isA<PlacesException>().having(
            (e) => e.message,
            'message',
            contains('PERMISSION_DENIED'),
          ),
        ),
      );
    });

    test('no network', () async {
      final repo = _repo(MockClient((_) async => throw Exception('offline')));
      await expectLater(repo.suggest('abc'), throwsA(isA<PlacesException>()));
    });

    test('place without coordinates', () async {
      final repo = _repo(MockClient((_) async => _json(<String, Object>{})));
      await expectLater(
        repo.select(
          const PlaceSuggestion(
            placeId: 'x',
            primary: 'x',
            secondary: '',
            fullText: 'x',
          ),
        ),
        throwsA(isA<PlacesException>()),
      );
    });
  });
}
