import 'dart:typed_data';

import 'package:erundz/data/device_actions.dart';
import 'package:erundz/data/saved_places_repository.dart';
import 'package:erundz/models/saved_place.dart';
import 'package:erundz/providers/saved_places_provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:erundz/data/pricing_repository.dart';
import 'package:erundz/providers/pricing_provider.dart';
import 'package:erundz/models/rider_model.dart';
import 'dart:async';

import 'package:erundz/data/auth_repository.dart';
import 'package:erundz/data/location_service.dart';
import 'package:erundz/data/payment_repository.dart';
import 'package:erundz/data/places_repository.dart';
import 'package:erundz/data/profile_repository.dart';
import 'package:erundz/data/tracking_repository.dart';
import 'package:erundz/data/promotion_repository.dart';
import 'package:erundz/data/request_repository.dart';
import 'package:erundz/main.dart';
import 'package:erundz/models/errand_request.dart';
import 'package:erundz/models/order_model.dart';
import 'package:erundz/models/payment_method.dart';
import 'package:erundz/models/place_selection.dart';
import 'package:erundz/models/promotion_model.dart';
import 'package:erundz/models/request_model.dart';
import 'package:erundz/models/tracking_models.dart';
import 'package:erundz/models/user_model.dart';
import 'package:erundz/providers/auth_provider.dart';
import 'package:erundz/providers/location_provider.dart';
import 'package:erundz/providers/payment_provider.dart';
import 'package:erundz/providers/places_provider.dart';
import 'package:erundz/providers/promotion_provider.dart';
import 'package:erundz/providers/request_provider.dart';
import 'package:erundz/providers/tracking_provider.dart';
import 'package:erundz/providers/user_provider.dart';
import 'package:erundz/screens/order_detail_screen.dart';
import 'package:erundz/screens/payment_screen.dart';
import 'package:erundz/utils/geo.dart';
import 'package:erundz/utils/money.dart';
import 'package:erundz/utils/phone.dart';
import 'package:erundz/widgets/bottom_nav.dart';
import 'package:erundz/widgets/service_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAuth implements AuthRepository {
  FakeAuth({String? userId})
    : _userId = userId; // ignore: prefer_initializing_formals

  String? _userId;
  final _changes = StreamController<String?>.broadcast();
  final sentTo = <String>[];

  @override
  String? get currentUserId => _userId;

  @override
  Stream<String?> get userIdChanges async* {
    yield _userId;
    yield* _changes.stream;
  }

  @override
  Future<void> sendOtp(String e164Phone) async => sentTo.add(e164Phone);

  @override
  Future<void> verifyOtp(String e164Phone, String code) async {
    if (code != '123456') throw Exception('bad code');
    _userId = 'user-1';
    _changes.add(_userId);
  }

  @override
  Future<void> signOut() async {
    _userId = null;
    _changes.add(null);
  }

  /// A token refresh that couldn't reach the server.
  void failConnection() => _changes.addError(Exception('Failed host lookup'));
}

class FakeProfiles implements ProfileRepository {
  UserModel user = const UserModel(id: 'user-1', phoneNumber: '+27821234567');

  @override
  Future<UserModel?> fetch(String userId) async => user;

  @override
  Future<UserModel> update(
    String userId, {
    required String firstName,
    required String lastName,
    required String email,
  }) async => user = UserModel(
    id: user.id,
    phoneNumber: user.phoneNumber,
    firstName: firstName,
    lastName: lastName,
    email: email,
    profilePictureUrl: user.profilePictureUrl,
  );

  /// What was uploaded last (null after a removal).
  Uint8List? photo;

  @override
  Future<UserModel> setPhoto(UserModel old, Uint8List? bytes) async {
    photo = bytes;
    return user = UserModel(
      id: old.id,
      phoneNumber: old.phoneNumber,
      firstName: old.firstName,
      lastName: old.lastName,
      email: old.email,
      profilePictureUrl: bytes == null ? null : 'https://photos.test/me.jpg',
    );
  }
}

class FakeSavedPlaces implements SavedPlacesRepository {
  final items = <SavedPlace>[];

  @override
  Future<List<SavedPlace>> list() async => List.of(items);

  @override
  Future<void> save(String label, PlaceSelection place) async {
    items.removeWhere((p) => p.label == label);
    items.add(SavedPlace(id: 'saved-$label', label: label, place: place));
  }

  @override
  Future<void> remove(String id) async => items.removeWhere((p) => p.id == id);
}

class FakePlaces implements PlacesRepository {
  bool failSuggest = false;
  final queries = <String>[];

  /// What "use my location" finds (nothing, unless a test sets it).
  PlaceSelection? nearestResult;

  static const _all = [
    PlaceSelection(
      placeId: 'p-cosmo',
      address: 'Cosmo City, Randburg, South Africa',
      lat: -25.9406,
      lng: 27.9686,
    ),
    PlaceSelection(
      placeId: 'p-sandton',
      address: 'Sandton City, Sandton, South Africa',
      lat: -26.1076,
      lng: 28.0567,
    ),
    PlaceSelection(
      placeId: 'p-rosebank',
      address: 'Rosebank Mall, Rosebank, South Africa',
      lat: -26.1457,
      lng: 28.0436,
    ),
  ];

  @override
  bool get requiresGoogleAttribution => false;

  @override
  Future<List<PlaceSuggestion>> suggest(String input) async {
    queries.add(input);
    if (failSuggest) throw const PlacesException('offline');
    return [
      for (final p in _all)
        if (p.address.toLowerCase().contains(input.toLowerCase()))
          PlaceSuggestion(
            placeId: p.placeId,
            primary: p.address.split(',').first,
            secondary: p.address.split(',').skip(1).join(',').trim(),
            fullText: p.address,
          ),
    ];
  }

  @override
  Future<PlaceSelection> select(PlaceSuggestion suggestion) async =>
      _all.firstWhere((p) => p.placeId == suggestion.placeId);

  @override
  Future<PlaceSelection?> nearest(double lat, double lng) async =>
      nearestResult;
}

class FakeRequests implements RequestRepository {
  final rows = <ErrandRequest>[];
  final orders = <OrderModel>[];
  RequestModel? lastModel;
  final rebooked = <String>[];
  final rebookMethods = <PaymentMethod?>[];
  final riderNames = <String, Rider>{};
  final _changes = StreamController<void>.broadcast();

  void _emit() => _changes.add(null);

  @override
  Stream<List<ErrandRequest>> watchRequests(String userId) async* {
    yield List.of(rows);
    await for (final _ in _changes.stream) {
      yield List.of(rows);
    }
  }

  @override
  Stream<List<OrderModel>> watchOrders(String userId) async* {
    yield List.of(orders);
    await for (final _ in _changes.stream) {
      yield List.of(orders);
    }
  }

  /// Seeds a request + order the way the server would.
  PlacedRequest seed({
    String id = 'abcdef12-0000-0000-0000-000000000000',
    String pickup = 'A',
    String delivery = 'B',
    String description = 'Parcel',
    int cents = 8000,
    double? lat,
    double? lng,
    double? deliveryLat,
    double? deliveryLng,
    String? instructions,
    String serviceType = 'instant_courier',
    String requestType = 'send',
    String? preferred,
    String? rebookedFrom,
    PaymentMethod method = PaymentMethod.card,
  }) {
    final request = ErrandRequest(
      id: id,
      serviceType: serviceType,
      requestType: requestType,
      pickupAddress: pickup,
      deliveryAddress: delivery,
      description: description,
      specialInstructions: instructions,
      budgetCents: cents,
      status: RequestStatus.pending,
      createdAt: DateTime(2026, 11, 17, 9, 30),
      pickupLat: lat,
      pickupLng: lng,
      deliveryLat: deliveryLat ?? lat,
      deliveryLng: deliveryLng ?? lng,
      preferredProviderId: preferred,
      rebookedFrom: rebookedFrom,
      paymentMethod: method,
    );
    final order = OrderModel(
      id: 'order-$id',
      requestId: id,
      status: 'pending',
      paymentStatus: PaymentStatus.pending,
      customerAmountCents: cents,
      paymentMethod: method,
    );
    rows.insert(0, request);
    orders.insert(0, order);
    _emit();
    return PlacedRequest(request: request, order: order);
  }

  @override
  Future<PlacedRequest> create(RequestModel request) async {
    lastModel = request;
    final json = request.toInsertJson();
    return seed(
      pickup: json['pickup_address'] as String,
      delivery: json['delivery_address'] as String,
      description: json['description'] as String,
      cents: request.budgetCents,
      lat: json['pickup_lat'] as double?,
      lng: json['pickup_lng'] as double?,
      instructions: json['special_instructions'] as String?,
      serviceType: json['service_type'] as String,
      requestType: json['request_type'] as String,
      method: request.paymentMethod,
    );
  }

  @override
  Future<PlacedRequest> rebook(
    String requestId, {
    PaymentMethod? method,
  }) async {
    rebooked.add(requestId);
    rebookMethods.add(method);
    final old = rows.firstWhere((r) => r.id == requestId);
    final order = orders.firstWhere((o) => o.requestId == requestId);
    return seed(
      id: 'beefbeef-0000-0000-0000-00000000000${rebooked.length}',
      pickup: old.pickupAddress,
      delivery: old.deliveryAddress,
      description: old.description,
      cents: old.budgetCents,
      serviceType: old.serviceType,
      requestType: old.requestType,
      preferred: order.providerId,
      rebookedFrom: requestId,
      method: method ?? old.paymentMethod,
    );
  }

  @override
  Future<Map<String, Rider>> riders() async => Map.of(riderNames);

  void setOrder(
    String orderId, {
    String? status,
    PaymentStatus? payment,
    String? provider,
    int? distanceM,
  }) {
    final i = orders.indexWhere((o) => o.id == orderId);
    final o = orders[i];
    orders[i] = OrderModel(
      id: o.id,
      requestId: o.requestId,
      status: status ?? o.status,
      paymentStatus: payment ?? o.paymentStatus,
      customerAmountCents: o.customerAmountCents,
      providerId: provider ?? o.providerId,
      routeDistanceM: distanceM ?? o.routeDistanceM,
      paymentMethod: o.paymentMethod,
    );
    _emit();
  }

  void markPaid(String orderId) =>
      setOrder(orderId, payment: PaymentStatus.paid);

  @override
  Future<void> cancel(String requestId) async {
    final i = rows.indexWhere((r) => r.id == requestId);
    final r = rows[i];
    rows[i] = ErrandRequest(
      id: r.id,
      serviceType: r.serviceType,
      requestType: r.requestType,
      pickupAddress: r.pickupAddress,
      deliveryAddress: r.deliveryAddress,
      description: r.description,
      budgetCents: r.budgetCents,
      status: RequestStatus.cancelled,
      createdAt: r.createdAt,
    );
    final j = orders.indexWhere((o) => o.requestId == requestId);
    final o = orders[j];
    orders[j] = OrderModel(
      id: o.id,
      requestId: o.requestId,
      status: 'cancelled',
      paymentStatus: o.paymentStatus,
      customerAmountCents: o.customerAmountCents,
      paymentMethod: o.paymentMethod,
    );
    _emit();
  }
}

class FakePayments implements PaymentRepository {
  FakePayments(this.requests);

  final FakeRequests requests;
  PaymentOutcome outcome = PaymentOutcome.paid;
  PaymentException? initError;
  final initialized = <String>[];
  int verifyCalls = 0;
  String? _orderId;

  @override
  Future<PaymentSession> initialize(String orderId) async {
    if (initError != null) throw initError!;
    initialized.add(orderId);
    _orderId = orderId;
    return const PaymentSession(
      authorizationUrl: 'https://checkout.paystack.com/abc123',
      reference: 'ERZ-TEST-1',
      callbackUrl: 'https://x.supabase.co/functions/v1/verify-payment',
    );
  }

  @override
  Future<PaymentOutcome> verify(String reference) async {
    verifyCalls++;
    // The real server marks the order paid; Realtime then updates the app.
    if (outcome == PaymentOutcome.paid) requests.markPaid(_orderId!);
    return outcome;
  }
}

class FakePricing implements PricingRepository {
  final quotes = <(GeoPoint, GeoPoint)>[];
  int priceCents = 8000;
  int rebookCents = 8000;
  QuoteException? error;

  @override
  Future<Quote> quote(GeoPoint pickup, GeoPoint delivery) async {
    quotes.add((pickup, delivery));
    if (error != null) throw error!;
    return Quote(
      id: 'quote-${quotes.length}',
      priceCents: priceCents,
      convenienceCents: 1500,
      distanceM: 5200,
      durationS: 900,
    );
  }

  @override
  Future<int> rebookPrice(String requestId) async => rebookCents;
}

class FakeTracking implements TrackingRepository {
  final _events = <String, List<OrderEvent>>{};
  final _locations = <String, ProviderLocation>{};
  final _eventSinks = <String, List<StreamController<List<OrderEvent>>>>{};
  final _locationSinks = <String, List<StreamController<ProviderLocation?>>>{};

  /// How many times a stream was subscribed, and how many are open right now.
  int subscriptions = 0;
  int activeListeners = 0;
  bool failNextEvents = false;

  final simulated = <(String, bool)>[];
  bool? lastPreferredBusy;
  SimulatorResult simulateResult = SimulatorResult.started;
  TrackingException? simulateError;

  @override
  Stream<List<OrderEvent>> watchEvents(String orderId) {
    late StreamController<List<OrderEvent>> c;
    c = StreamController<List<OrderEvent>>(
      onListen: () {
        subscriptions++;
        activeListeners++;
        _eventSinks.putIfAbsent(orderId, () => []).add(c);
        if (failNextEvents) {
          failNextEvents = false;
          c.addError(Exception('socket closed'));
        } else {
          c.add(List.of(_events[orderId] ?? const []));
        }
      },
      onCancel: () {
        activeListeners--;
        _eventSinks[orderId]?.remove(c);
      },
    );
    return c.stream;
  }

  @override
  Stream<ProviderLocation?> watchProviderLocation(String orderId) {
    late StreamController<ProviderLocation?> c;
    c = StreamController<ProviderLocation?>(
      onListen: () {
        subscriptions++;
        activeListeners++;
        _locationSinks.putIfAbsent(orderId, () => []).add(c);
        c.add(_locations[orderId]);
      },
      onCancel: () {
        activeListeners--;
        _locationSinks[orderId]?.remove(c);
      },
    );
    return c.stream;
  }

  /// A step happens; everyone listening hears about it.
  void pushEvent(String orderId, String status) {
    recordEvent(orderId, status);
    for (final c in List.of(_eventSinks[orderId] ?? const [])) {
      c.add(List.of(_events[orderId]!));
    }
  }

  /// A step happens while nobody is listening (the connection is down): it is
  /// only seen when the app subscribes again and refetches.
  void recordEvent(String orderId, String status) {
    _events
        .putIfAbsent(orderId, () => [])
        .add(
          OrderEvent(
            status: status,
            createdAt: DateTime(
              2026,
              11,
              24,
              10,
              _events[orderId]?.length ?? 0,
            ),
          ),
        );
  }

  void pushLocation(String orderId, double lat, double lng) {
    final loc = ProviderLocation(
      orderId: orderId,
      providerId: 'rider-1',
      lat: lat,
      lng: lng,
      updatedAt: DateTime(2026, 11, 24, 10),
    );
    _locations[orderId] = loc;
    for (final c in List.of(_locationSinks[orderId] ?? const [])) {
      c.add(loc);
    }
  }

  @override
  Future<SimulatorResult> simulateProvider(
    String orderId, {
    bool markPaid = false,
    bool preferredBusy = false,
  }) async {
    simulated.add((orderId, markPaid));
    lastPreferredBusy = preferredBusy;
    if (simulateError != null) throw simulateError!;
    return simulateResult;
  }

  /// The road route the server would return; null means "no route".
  String? polyline;
  int routeCalls = 0;

  @override
  Future<String?> fetchRoute(String orderId) async {
    routeCalls++;
    return polyline;
  }
}

/// Controls whether the app thinks the internet is reachable.
class ReachabilityFake {
  bool value = true;
  final _changes = StreamController<bool>.broadcast();

  Stream<bool> get stream async* {
    yield value;
    yield* _changes.stream;
  }

  void set(bool v) {
    value = v;
    _changes.add(v);
  }
}

class FakeLocation implements LocationService {
  int asked = 0;

  @override
  Future<GeoPoint?> current() async {
    asked++;
    return const GeoPoint(-26.0213, 27.9290);
  }
}

class FakePromos implements PromotionRepository {
  FakePromos(this.items);

  final List<Promotion> items;

  @override
  Future<List<Promotion>> active() async => items;
}

const _promo = Promotion(
  id: 'p1',
  title: 'Weekly Special',
  description: '20% off',
  cta: 'Claim Now',
);

/// Cosmo City, as a picked place.
const _cosmo = PlaceSelection(
  placeId: 'p-cosmo',
  address: 'Cosmo City, Randburg, South Africa',
  lat: -25.9406,
  lng: 27.9686,
);

class Harness {
  Harness() {
    payments = FakePayments(requests);
  }

  final requests = FakeRequests();
  final places = FakePlaces();
  final tracking = FakeTracking();
  final pricing = FakePricing();
  final location = FakeLocation();
  final reachability = ReachabilityFake();
  final profiles = FakeProfiles();
  final saved = FakeSavedPlaces();
  XFile? nextPhoto;
  final dialled = <String>[];
  late final FakePayments payments;
  CheckoutResult checkout = CheckoutResult.returned;
  int checkoutsShown = 0;
}

void _tallPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 3200);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Widget _app(
  Harness h, {
  bool signedIn = true,
  List<Promotion> promos = const [_promo],
  FakeAuth? auth,
  bool devAuth = false,
}) => ProviderScope(
  overrides: [
    devAuthActiveProvider.overrideWithValue(devAuth),
    authProvider.overrideWithValue(
      auth ?? FakeAuth(userId: signedIn ? 'user-1' : null),
    ),
    profileRepositoryProvider.overrideWithValue(h.profiles),
    savedPlacesRepositoryProvider.overrideWithValue(h.saved),
    photoPickProvider.overrideWithValue(
      ({required camera}) async => h.nextPhoto,
    ),
    dialProvider.overrideWithValue((number) async {
      h.dialled.add(number);
      return true;
    }),
    requestRepositoryProvider.overrideWithValue(h.requests),
    promotionRepositoryProvider.overrideWithValue(FakePromos(promos)),
    placesRepositoryProvider.overrideWithValue(h.places),
    trackingRepositoryProvider.overrideWithValue(h.tracking),
    pricingRepositoryProvider.overrideWithValue(h.pricing),
    locationServiceProvider.overrideWithValue(h.location),
    reachabilityProvider.overrideWith((ref) => h.reachability.stream),
    paymentRepositoryProvider.overrideWithValue(h.payments),
    checkoutLauncherProvider.overrideWithValue((context, session) async {
      h.checkoutsShown++;
      return h.checkout;
    }),
  ],
  child: const ErundzApp(splash: false),
);

Future<Harness> _pump(
  WidgetTester tester, {
  bool signedIn = true,
  List<Promotion> promos = const [_promo],
  FakeAuth? auth,
  bool devAuth = false,
}) async {
  _tallPhone(tester);
  final h = Harness();
  await tester.pumpWidget(
    _app(h, signedIn: signedIn, promos: promos, auth: auth, devAuth: devAuth),
  );
  await tester.pumpAndSettle();
  return h;
}

/// Types into an address field, waits out the debounce, picks a suggestion.
Future<void> _pickPlace(
  WidgetTester tester,
  String label,
  String typed,
  String primary,
) async {
  await tester.enterText(find.widgetWithText(TextFormField, label), typed);
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pump();
  await tester.tap(
    find.descendant(
      of: find.byKey(const Key('place-suggestions')),
      matching: find.text(primary),
    ),
  );
  await tester.pumpAndSettle();
}

/// Taps a service on the home page: the route opens right there.
Future<void> _startRide(WidgetTester tester, [String service = 'Send']) async {
  await tester.tap(find.text(service).first);
  await tester.pumpAndSettle();
}

/// Types into a route field, waits out the debounce, picks a suggestion.
Future<void> _pickRoute(
  WidgetTester tester,
  String field,
  String typed,
  String primary,
) async {
  await tester.enterText(find.byKey(Key('route-$field')), typed);
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pump();
  await tester.tap(
    find.descendant(
      of: find.byKey(const Key('route-entry')),
      matching: find.text(primary),
    ),
  );
  await tester.pumpAndSettle();
}

/// Both places and what is being moved: the options are showing afterwards.
Future<void> _fillRide(WidgetTester tester) async {
  await _pickRoute(tester, 'pickup', 'Cosmo', 'Cosmo City');
  await _pickRoute(tester, 'delivery', 'Sandton', 'Sandton City');
  await tester.enterText(
    find.byKey(const Key('ride-description')),
    'Groceries',
  );
  await tester.pumpAndSettle();
}

/// The big button, optionally after choosing how to pay.
Future<void> _requestRide(WidgetTester tester, {PaymentMethod? method}) async {
  if (method != null) {
    await tester.tap(find.byKey(Key('method-${method.dbValue}')));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byKey(const Key('ride-request')));
  await tester.pumpAndSettle();
}

String _badge(WidgetTester tester) => tester
    .widget<Text>(
      find.descendant(
        of: find.byKey(const Key('stage-badge')),
        matching: find.byType(Text),
      ),
    )
    .data!;

void main() {
  group('following the road', () {
    // East along one street, then north up another.
    const road = [
      GeoPoint(-26.0000, 28.0000),
      GeoPoint(-26.0000, 28.0100),
      GeoPoint(-25.9900, 28.0100),
    ];

    test('decodes a Google polyline', () {
      final points = decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
      expect(points.length, 3);
      expect(points.first.lat, closeTo(38.5, 1e-5));
      expect(points.last.lng, closeTo(-126.453, 1e-5));
      expect(decodePolyline(''), isEmpty);
    });

    test('the rider turns the corner instead of cutting across', () {
      final glide = MarkerGlide()
        ..moveTo(road.first)
        ..moveTo(road.last, route: road)
        ..update(0.25);
      expect(glide.shown!.lat, closeTo(-26.0, 1e-5), reason: 'on street one');
      expect(glide.heading, closeTo(90, 1), reason: 'heading east');

      glide.update(0.75);
      expect(glide.shown!.lng, closeTo(28.01, 1e-5), reason: 'on street two');
      expect(glide.heading, closeTo(0, 1), reason: 'heading north');

      glide.update(1);
      expect(glide.shown!.lat, closeTo(road.last.lat, 1e-6));
    });

    test('away from the route it moves in a straight line', () {
      expect(
        pathBetween(road, const GeoPoint(-26.05, 28.0), road.last),
        hasLength(2),
      );
    });
  });

  group('money and phone helpers', () {
    test('formatRand shows rands from cents', () {
      expect(formatRand(8000), 'R80');
      expect(formatRand(8050), 'R80.50');
      expect(formatRand(5), 'R0.05');
      expect(formatRand(0), 'R0');
      expect(formatRand(-1250), '-R12.50');
    });

    test('accepts common South African phone formats', () {
      for (final input in [
        '082 123 4567',
        '82 123 4567',
        '+27 82 123 4567',
        '27821234567',
        '0821234567',
      ]) {
        expect(normalizeSaMobile(input), '+27821234567', reason: input);
      }
    });

    test('rejects landlines, short and foreign numbers', () {
      for (final input in ['011 123 4567', '12345', '', '+1 202 555 0100']) {
        expect(normalizeSaMobile(input), isNull, reason: input);
      }
    });
  });

  group('request payload', () {
    test('carries coordinates and a price in cents', () {
      const request = RequestModel(
        service: ServiceType.send,
        pickup: 'typed',
        delivery: 'typed',
        description: 'Groceries',
        budgetCents: 8000,
        instructions: 'Inspect it',
        pickupPlace: PlaceSelection(
          placeId: 'a',
          address: 'Cosmo City, Randburg',
          lat: -25.9,
          lng: 27.9,
        ),
        deliveryPlace: PlaceSelection(
          placeId: 'b',
          address: 'Sandton City',
          lat: -26.1,
          lng: 28.0,
        ),
      );
      final json = request.toInsertJson();
      expect(json['pickup_address'], 'Cosmo City, Randburg');
      expect(json['pickup_lat'], -25.9);
      expect(json['delivery_lng'], 28.0);
      expect(
        json.containsKey('budget_cents'),
        isFalse,
        reason: 'server priced',
      );
      expect(json['service_type'], 'personal_convenience');
      expect(json.containsKey('budget'), isFalse);
      // Nothing the server decides can be set from the app.
      for (final key in ['status', 'provider_id', 'customer_id', 'amount']) {
        expect(json.containsKey(key), isFalse, reason: key);
      }
    });
  });

  group('cash orders', () {
    OrderModel order(
      String status, {
      PaymentStatus pay = PaymentStatus.pending,
      PaymentMethod method = PaymentMethod.cash,
    }) => OrderModel(
      id: 'o',
      requestId: 'r',
      status: status,
      paymentStatus: pay,
      customerAmountCents: 8000,
      paymentMethod: method,
    );

    test('start at Requested, with no payment to wait for', () {
      final cash = order('pending');
      expect(cash.stage, OrderStage.requested);
      expect(cash.canPay, isFalse);
      expect(cash.paymentLabel, 'Pay in cash');
      expect(cash.flow.first, OrderStage.requested);
      expect(OrderStage.requested.eventStatus, 'placed');
      expect(OrderStage.requested.flowIndex, 0);

      // The same order paid by card waits for the money.
      final card = order('pending', method: PaymentMethod.card);
      expect(card.stage, OrderStage.unpaid);
      expect(card.canPay, isTrue);
      expect(card.flow.first, OrderStage.paid);
    });

    test('follow the rider like any other, and are paid on delivery', () {
      expect(order('accepted').stage, OrderStage.accepted);
      expect(order('on_the_way').stage, OrderStage.onTheWay);
      final delivered = order('delivered', pay: PaymentStatus.paid);
      expect(delivered.stage, OrderStage.delivered);
      expect(delivered.paymentLabel, 'Paid in cash');
      expect(order('cancelled').stage, OrderStage.cancelled);
    });

    test('are sent to the database as cash', () {
      const model = RequestModel(
        service: ServiceType.send,
        pickup: 'A',
        delivery: 'B',
        description: 'Parcel',
        budgetCents: 8000,
        paymentMethod: PaymentMethod.cash,
      );
      expect(model.toInsertJson()['payment_method'], 'cash');
      expect(PaymentMethod.parse('cash'), PaymentMethod.cash);
      expect(PaymentMethod.parse(null), PaymentMethod.card);
    });
  });

  group('checkout page safety', () {
    test('only Paystack https pages are loaded', () {
      expect(
        PaymentScreen.isTrustedCheckoutUrl('https://checkout.paystack.com/x'),
        isTrue,
      );
      for (final bad in [
        'http://checkout.paystack.com/x',
        'https://paystack.com.evil.com/x',
        'https://evilpaystack.com/x',
        'javascript:alert(1)',
        'https://example.com/',
        '',
      ]) {
        expect(PaymentScreen.isTrustedCheckoutUrl(bad), isFalse, reason: bad);
      }
    });
  });

  testWidgets('a connection problem never throws a signed-in user to login', (
    tester,
  ) async {
    final auth = FakeAuth(userId: 'user-1');
    await _pump(tester, auth: auth);
    expect(find.text('Pick a service'), findsOneWidget);

    auth.failConnection();
    await tester.pump();
    expect(find.text('Pick a service'), findsOneWidget);
    expect(find.text("What's your number?"), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Pick a service'), findsOneWidget);
  });

  testWidgets('the login screen has no dev copy, even in a dev build', (
    tester,
  ) async {
    await _pump(tester, signedIn: false, devAuth: true);
    expect(find.byKey(const Key('dev-mode-notice')), findsNothing);
    expect(find.textContaining('Dev mode'), findsNothing);
    expect(find.textContaining('No SMS'), findsNothing);
    expect(find.text('Send code'), findsOneWidget);
    expect(find.text('Get It Done Your Way'), findsOneWidget);
  });

  testWidgets('the app opens with the animated logo, then the login', (
    tester,
  ) async {
    _tallPhone(tester);
    final h = Harness();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          devAuthActiveProvider.overrideWithValue(false),
          authProvider.overrideWithValue(FakeAuth(userId: null)),
        ],
        child: const ErundzApp(),
      ),
    );
    expect(find.byKey(const Key('splash')), findsOneWidget);
    expect(find.text('Send code'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.text('Erundz'), findsOneWidget);
    expect(find.text('Get It Done Your Way'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('splash')), findsNothing);
    expect(find.text('Send code'), findsOneWidget);
    expect(h.requests.rows, isEmpty);
  });

  testWidgets('the login screen offers sign up, and both reach the code', (
    tester,
  ) async {
    await _pump(tester, signedIn: false);
    expect(find.byKey(const Key('mode-login')), findsOneWidget);
    expect(find.byKey(const Key('mode-signup')), findsOneWidget);
    expect(find.text("What's your number?"), findsOneWidget);
    expect(find.text('New to Erundz? Sign up'), findsOneWidget);

    await tester.tap(find.byKey(const Key('mode-signup')));
    await tester.pumpAndSettle();
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('Already have an account? Log in'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '821234567');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your code'), findsOneWidget);

    // The link switches back.
    await tester.tap(find.text('Change number'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mode-link')));
    await tester.pumpAndSettle();
    expect(find.text("What's your number?"), findsOneWidget);
  });

  testWidgets('signed out: login, then OTP signs in to the app', (
    tester,
  ) async {
    final auth = FakeAuth();
    await _pump(tester, auth: auth);

    expect(find.text("What's your number?"), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '12345');
    await tester.tap(find.text('Send code'));
    await tester.pump();
    expect(
      find.text('Enter a valid South African mobile number'),
      findsOneWidget,
    );
    expect(auth.sentTo, isEmpty);

    await tester.enterText(find.byType(TextFormField), '082 123 4567');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(auth.sentTo, ['+27821234567']);

    await tester.enterText(find.byType(TextField), '000000');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-error')), findsOneWidget);

    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();
    expect(find.text('Pick a service'), findsOneWidget);
  });

  testWidgets('home shows the four services and a live promo', (tester) async {
    await _pump(tester);
    expect(find.text('Pick a service'), findsOneWidget);
    for (final label in ['Send', 'Receive', 'Shopper', 'Custom']) {
      expect(find.text(label), findsWidgets);
    }
    expect(find.text('Weekly Special'), findsOneWidget);
  });

  testWidgets('home collapses the promo when there are none', (tester) async {
    await _pump(tester, promos: const []);
    expect(find.text('Weekly Special'), findsNothing);
    expect(find.text('Send'), findsWidgets);
  });

  group('home page', () {
    const requestId = 'abcdef12-0000-0000-0000-0000000000bb';
    const orderId = 'order-$requestId';

    testWidgets('survives a first frame before the screen has a size', (
      tester,
    ) async {
      // Real phones can build the app while the view is still 0 x 0.
      tester.view.physicalSize = Size.zero;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final h = Harness();
      await tester.pumpWidget(_app(h));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(1080, 3200);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(ServiceCard), findsNWidgets(4));
      expect(find.text('Pick a service'), findsOneWidget);
    });

    // Positions on the 360 x 800 phone this group is mostly about.
    Future<Harness> pumpPhone(
      WidgetTester tester, {
      List<Promotion> promos = const [_promo],
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final h = Harness();
      await tester.pumpWidget(_app(h, promos: promos));
      await tester.pumpAndSettle();
      return h;
    }

    final cards = find.byType(ServiceCard);
    final panel = find.byKey(const Key('service-panel'));
    final handle = find.byKey(const Key('sheet-handle'));
    final scroller = find.byKey(const Key('service-scroller'));
    final search = find.text('What are we moving?');

    Future<void> dragSheet(WidgetTester tester, double dy) async {
      await tester.fling(handle, Offset(0, dy), 1500);
      await tester.pumpAndSettle();
    }

    testWidgets('starts with all four services and some map above', (
      tester,
    ) async {
      await pumpPhone(tester);
      final nav = tester.getRect(find.byType(FloatingBottomNav));
      expect(cards, findsNWidgets(4));
      expect(scroller, findsNothing);
      for (var i = 0; i < 4; i++) {
        final card = tester.getRect(cards.at(i));
        expect(card.right, lessThanOrEqualTo(360), reason: 'card $i');
        expect(card.bottom, lessThan(nav.top), reason: 'card $i');
      }
      // Two to a row.
      expect(tester.getRect(cards.at(1)).top, tester.getRect(cards.at(0)).top);
      expect(
        tester.getRect(cards.at(2)).top,
        greaterThan(tester.getRect(cards.at(0)).bottom),
      );
      // A comfortable gap to the nav, and map showing under the search bar.
      expect(
        nav.top - tester.getRect(cards.at(3)).bottom,
        inInclusiveRange(20, 44),
      );
      expect(search, findsOneWidget);
      expect(tester.getRect(search).top, inInclusiveRange(36, 90));
      expect(
        tester.getRect(panel).top - tester.getRect(search).bottom,
        greaterThan(60),
      );
      expect(find.text('Map preview unavailable'), findsOneWidget);
    });

    testWidgets('drags up to cover the map, and back', (tester) async {
      await pumpPhone(tester);
      final start = tester.getRect(panel).top;

      await dragSheet(tester, -400);
      expect(tester.getRect(panel).top, closeTo(0, 1));
      expect(search, findsOneWidget, reason: 'now inside the sheet');
      expect(find.descendant(of: panel, matching: search), findsOneWidget);
      expect(find.byTooltip('Centre the map'), findsNothing);

      // A short pull down from the top lands in the middle, not the bottom.
      await dragSheet(tester, 100);
      expect(tester.getRect(panel).top, closeTo(start, 1));
    });

    testWidgets('lowest level: a row with two services and a peek', (
      tester,
    ) async {
      await pumpPhone(tester);
      final start = tester.getRect(panel).top;

      await dragSheet(tester, 300);
      expect(tester.getRect(panel).top, greaterThan(start + 100));
      expect(scroller, findsOneWidget);
      final nav = tester.getRect(find.byType(FloatingBottomNav));
      expect(tester.getRect(cards.at(0)).bottom, lessThan(nav.top));
      expect(tester.getRect(cards.at(1)).right, lessThan(360));
      expect(tester.getRect(cards.at(2)).left, lessThan(360));
      expect(tester.getRect(cards.at(2)).right, greaterThan(360));

      await tester.drag(scroller, const Offset(-600, 0));
      await tester.pumpAndSettle();
      expect(tester.getRect(cards.at(3)).right, lessThanOrEqualTo(360));

      // It stops there; it cannot be dragged away.
      final low = tester.getRect(panel).top;
      await dragSheet(tester, 300);
      expect(tester.getRect(panel).top, closeTo(low, 1));
    });

    testWidgets('tapping the handle steps through the levels', (tester) async {
      await pumpPhone(tester);
      final start = tester.getRect(panel).top;
      await tester.tap(handle);
      await tester.pumpAndSettle();
      expect(tester.getRect(panel).top, closeTo(0, 1));
      await tester.tap(handle);
      await tester.pumpAndSettle();
      expect(tester.getRect(panel).top, closeTo(start, 1));
    });

    testWidgets('after a route, the sheet is back at its middle layout', (
      tester,
    ) async {
      await pumpPhone(tester);
      final start = tester.getRect(panel).top;
      expect(scroller, findsNothing, reason: 'the grid, not a sideways row');

      // Drag it right down, then go through a ride route and back out.
      await dragSheet(tester, 300);
      expect(scroller, findsOneWidget);
      await tester.tap(find.text('What are we moving?').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('route-entry')), findsOneWidget);
      await tester.tap(find.byKey(const Key('route-close')));
      await tester.pumpAndSettle();

      expect(tester.getRect(panel).top, closeTo(start, 1));
      expect(scroller, findsNothing, reason: 'not the one-row layout again');
    });

    testWidgets('small screens and large text do not overflow', (tester) async {
      tester.view.physicalSize = const Size(960, 1704); // 320 x 568
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(_app(Harness()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await dragSheet(tester, 300);
      await dragSheet(tester, -500);
      await dragSheet(tester, -500);
      expect(tester.takeException(), isNull);
    });

    testWidgets('asks for the location to centre the map', (tester) async {
      final h = await _pump(tester);
      expect(h.location.asked, 1);
    });

    testWidgets('an active order shows on the home map and opens full screen', (
      tester,
    ) async {
      final h = await _pump(tester);
      expect(find.byKey(const Key('order-card')), findsNothing);
      expect(h.tracking.activeListeners, 0);

      h.requests.seed(
        id: requestId,
        lat: -25.94,
        lng: 27.96,
        deliveryLat: -26.10,
        deliveryLng: 28.05,
      );
      h.requests.markPaid(orderId);
      h.requests.setOrder(orderId, status: 'on_the_way');
      await tester.pumpAndSettle();
      h.tracking.pushLocation(orderId, -26.0, 28.0);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('order-card')), findsOneWidget);
      expect(find.textContaining('Arriving in approx.'), findsOneWidget);
      expect(h.tracking.activeListeners, 1, reason: 'following the rider');
      expect(h.tracking.routeCalls, 1, reason: 'asked for the road route');

      // Leaving the Home tab stops following.
      await tester.tap(find.text('Activity'));
      await tester.pumpAndSettle();
      expect(h.tracking.activeListeners, 0);

      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('order-card')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('stage-badge')), findsOneWidget);
    });

    testWidgets('the order card goes away once delivered', (tester) async {
      final h = await _pump(tester);
      h.requests.seed(id: requestId);
      h.requests.markPaid(orderId);
      h.requests.setOrder(orderId, status: 'accepted');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('order-card')), findsOneWidget);

      h.requests.setOrder(orderId, status: 'delivered');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('order-card')), findsNothing);
    });
  });

  group('asking for a ride, on the home page', () {
    String price(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const Key('price-amount'))).data!;

    testWidgets('a service opens the route in place, not a new form', (
      tester,
    ) async {
      await _pump(tester);
      await _startRide(tester);
      expect(find.byKey(const Key('route-entry')), findsOneWidget);
      expect(find.text('Your route'), findsOneWidget);
      expect(find.text('Where to?'), findsWidgets);
      expect(find.byType(FloatingBottomNav), findsNothing);

      await tester.tap(find.byKey(const Key('route-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('route-entry')), findsNothing);
      expect(find.text('Pick a service'), findsOneWidget);
      expect(find.byType(FloatingBottomNav), findsOneWidget);
    });

    testWidgets('the search bar starts the same route', (tester) async {
      await _pump(tester);
      await tester.tap(find.text('What are we moving?').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('route-entry')), findsOneWidget);
    });

    testWidgets('searches after a pause, not on every keystroke', (
      tester,
    ) async {
      final h = await _pump(tester);
      await _startRide(tester);

      final field = find.byKey(const Key('route-pickup'));
      await tester.enterText(field, 'Co');
      await tester.pump(const Duration(milliseconds: 400));
      expect(h.places.queries, isEmpty, reason: 'under 3 characters');

      await tester.enterText(field, 'Cos');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(field, 'Cosm');
      await tester.pump(const Duration(milliseconds: 100));
      expect(h.places.queries, isEmpty, reason: 'still typing');

      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(h.places.queries, ['Cosm'], reason: 'one search, latest text');
      expect(find.text('Cosmo City'), findsOneWidget);
    });

    testWidgets('where you are fills the pickup, then asks where to', (
      tester,
    ) async {
      final h = Harness();
      h.places.nearestResult = const PlaceSelection(
        placeId: 'p-here',
        address: '12 Main Road, Cosmo City',
        lat: -26.0213,
        lng: 27.929,
      );
      _tallPhone(tester);
      await tester.pumpWidget(_app(h));
      await tester.pumpAndSettle();
      await _startRide(tester);

      expect(
        tester
            .widget<TextField>(find.byKey(const Key('route-pickup')))
            .controller!
            .text,
        '12 Main Road, Cosmo City',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('route-delivery')))
            .focusNode!
            .hasFocus,
        isTrue,
      );
      // One place is enough to carry on: the second one opens the options.
      await _pickRoute(tester, 'delivery', 'Sandton', 'Sandton City');
      expect(find.byKey(const Key('ride-options')), findsOneWidget);
    });

    testWidgets('free text that was never picked goes nowhere', (tester) async {
      final h = await _pump(tester);
      await _startRide(tester);
      await tester.enterText(
        find.byKey(const Key('route-pickup')),
        'somewhere I typed',
      );
      await tester.pump(const Duration(milliseconds: 350));
      await _pickRoute(tester, 'delivery', 'Sandton', 'Sandton City');
      expect(find.byKey(const Key('ride-options')), findsNothing);
      expect(h.pricing.quotes, isEmpty);
    });

    testWidgets('the same place twice is refused', (tester) async {
      await _pump(tester);
      await _startRide(tester);
      await _pickRoute(tester, 'pickup', 'Cosmo', 'Cosmo City');
      await _pickRoute(tester, 'delivery', 'Cosmo', 'Cosmo City');
      expect(find.byKey(const Key('same-place')), findsOneWidget);
      expect(find.byKey(const Key('ride-options')), findsNothing);
    });

    testWidgets('if Places is down, nothing is priced', (tester) async {
      final h = await _pump(tester);
      h.places.failSuggest = true;
      await _startRide(tester);
      await tester.enterText(find.byKey(const Key('route-pickup')), 'Cosmo');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(
        find.textContaining('Suggestions are unavailable'),
        findsOneWidget,
      );
      expect(h.pricing.quotes, isEmpty);
    });

    testWidgets('both places show the option and its price', (tester) async {
      final h = await _pump(tester);
      h.pricing.priceCents = 9100;
      await _startRide(tester);
      await _pickRoute(tester, 'pickup', 'Cosmo', 'Cosmo City');
      expect(find.byKey(const Key('ride-options')), findsNothing);
      await _pickRoute(tester, 'delivery', 'Sandton', 'Sandton City');

      expect(find.byKey(const Key('ride-options')), findsOneWidget);
      expect(find.byKey(const Key('route-entry')), findsNothing);
      expect(find.text('Erundz Bike'), findsOneWidget);
      expect(h.pricing.quotes, hasLength(1));
      expect(price(tester), 'R91');
      expect(find.textContaining('5.2 km'), findsOneWidget);
      expect(find.text('Request Erundz Bike · R91'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('ride-instructions')),
        'Inspect it first',
      );
      await tester.pumpAndSettle();
      expect(price(tester), 'R106');
      expect(h.pricing.quotes, hasLength(1), reason: 'no second lookup');
    });

    testWidgets('the request needs something to move', (tester) async {
      final h = await _pump(tester);
      await _startRide(tester);
      await _pickRoute(tester, 'pickup', 'Cosmo', 'Cosmo City');
      await _pickRoute(tester, 'delivery', 'Sandton', 'Sandton City');
      await tester.tap(find.byKey(const Key('ride-request')));
      await tester.pumpAndSettle();
      expect(h.requests.rows, isEmpty);

      await tester.tap(find.text('Groceries'));
      await tester.pumpAndSettle();
      await _requestRide(tester);
      expect(h.requests.rows, hasLength(1));
    });

    testWidgets('the route can be changed from the options', (tester) async {
      final h = await _pump(tester);
      await _startRide(tester);
      await _fillRide(tester);

      await tester.tap(find.byKey(const Key('trip-row')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('route-entry')), findsOneWidget);
      expect(find.byKey(const Key('route-continue')), findsOneWidget);

      await _pickRoute(tester, 'delivery', 'Rosebank', 'Rosebank Mall');
      expect(find.byKey(const Key('ride-options')), findsOneWidget);
      expect(h.pricing.quotes, hasLength(2));
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('ride-description')))
            .controller!
            .text,
        'Groceries',
        reason: 'what you typed is kept',
      );
    });

    testWidgets('no price means no request, until trying again works', (
      tester,
    ) async {
      final h = await _pump(tester);
      h.pricing.error = const QuoteException('unreachable');
      await _startRide(tester);
      await _fillRide(tester);
      expect(find.textContaining("couldn't price"), findsOneWidget);
      await tester.tap(find.byKey(const Key('ride-request')));
      await tester.pumpAndSettle();
      expect(h.requests.rows, isEmpty);

      h.pricing.error = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('price-amount')), findsOneWidget);
    });

    testWidgets('a saved place fills a field in one tap', (tester) async {
      final h = await _pump(tester);
      await ProviderScope.containerOf(
        tester.element(find.byType(ErundzApp)),
      ).read(savedPlacesProvider.notifier).save('Home', _cosmo);
      await _startRide(tester);

      await tester.tap(find.byKey(const Key('route-pickup')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('saved-Home-pickup')));
      await tester.pumpAndSettle();
      await _pickRoute(tester, 'delivery', 'Sandton', 'Sandton City');
      await tester.enterText(
        find.byKey(const Key('ride-description')),
        'Groceries',
      );
      await tester.pumpAndSettle();
      await _requestRide(tester, method: PaymentMethod.cash);

      final sent = h.requests.lastModel!.toInsertJson();
      expect(sent['pickup_address'], _cosmo.address);
      expect(sent['pickup_lat'], _cosmo.lat);
    });

    testWidgets('a request keeps its places, quote and payment method', (
      tester,
    ) async {
      final h = await _pump(tester);
      await _startRide(tester);
      await _fillRide(tester);
      await _requestRide(tester, method: PaymentMethod.cash);

      final model = h.requests.lastModel!;
      expect(model.pickupPlace!.lat, -25.9406);
      expect(model.deliveryPlace!.placeId, 'p-sandton');
      expect(model.budgetCents, 8000);
      final json = model.toInsertJson();
      expect(json['pickup_address'], 'Cosmo City, Randburg, South Africa');
      expect(json['delivery_lat'], -26.1076);
      expect(json['quote_id'], 'quote-1');
      expect(json['payment_method'], 'cash');
    });

    testWidgets('instructions make it a personal convenience request', (
      tester,
    ) async {
      final h = await _pump(tester);
      await _startRide(tester, 'Receive');
      await _pickRoute(tester, 'pickup', 'Rosebank', 'Rosebank Mall');
      await _pickRoute(tester, 'delivery', 'Sandton', 'Sandton City');
      await tester.enterText(
        find.byKey(const Key('ride-description')),
        'Prescription',
      );
      await tester.enterText(
        find.byKey(const Key('ride-instructions')),
        'Inspect it first',
      );
      await _requestRide(tester);

      final json = h.requests.lastModel!.toInsertJson();
      expect(json['service_type'], 'personal_convenience');
      expect(json['request_type'], 'receive');
      expect(json['special_instructions'], 'Inspect it first');
      expect(h.requests.lastModel!.budgetCents, 9500);
    });
  });

  group('payment', () {
    const orderId = 'order-abcdef12-0000-0000-0000-000000000000';

    testWidgets('card: saves, pays, and the home page shows it paid', (
      tester,
    ) async {
      final h = await _pump(tester);
      await _startRide(tester);
      await _fillRide(tester);
      await _requestRide(tester);

      expect(h.requests.rows, hasLength(1));
      expect(h.requests.lastModel!.paymentMethod, PaymentMethod.card);
      expect(
        h.payments.initialized,
        [orderId],
        reason: 'the app sends only the order id, never an amount',
      );
      expect(h.checkoutsShown, 1);
      expect(h.payments.verifyCalls, 1, reason: 'the server is asked, always');

      // The request shows up on the same home page, under the map.
      expect(find.byKey(const Key('route-entry')), findsNothing);
      expect(find.byKey(const Key('ride-options')), findsNothing);
      expect(find.byKey(const Key('order-card')), findsOneWidget);
      expect(_badge(tester), 'Paid');
      expect(find.text('Finding you a rider'), findsOneWidget);
      expect(find.byKey(const Key('pay-now-button')), findsNothing);
    });

    testWidgets('cash: no checkout, and it goes straight to the riders', (
      tester,
    ) async {
      final h = await _pump(tester);
      await _startRide(tester);
      await _fillRide(tester);
      expect(find.byKey(const Key('method-hint')), findsOneWidget);
      await _requestRide(tester, method: PaymentMethod.cash);

      expect(h.requests.rows, hasLength(1));
      expect(h.checkoutsShown, 0);
      expect(h.payments.initialized, isEmpty);
      expect(find.byKey(const Key('order-card')), findsOneWidget);
      expect(_badge(tester), 'Requested');
      expect(find.text('Finding you a rider'), findsOneWidget);
      expect(find.text('Pay in cash'), findsOneWidget);
      expect(find.byKey(const Key('pay-now-button')), findsNothing);
      expect(find.byKey(const Key('cancel-button')), findsOneWidget);
    });

    testWidgets('a cancelled payment leaves the order waiting for payment', (
      tester,
    ) async {
      final h = await _pump(tester);
      h.checkout = CheckoutResult.cancelled;
      h.payments.outcome = PaymentOutcome.unpaid;
      await _startRide(tester);
      await _fillRide(tester);
      await _requestRide(tester);

      expect(find.textContaining("Payment wasn't completed"), findsOneWidget);
      expect(find.text('Waiting for payment'), findsOneWidget);
      expect(find.text('Pay R80'), findsOneWidget, reason: 'can retry');
      expect(h.tracking.simulated, isEmpty, reason: 'unpaid: no rider yet');

      h.checkout = CheckoutResult.returned;
      h.payments.outcome = PaymentOutcome.paid;
      await tester.tap(find.text('Pay R80'));
      await tester.pumpAndSettle();
      expect(_badge(tester), 'Paid');
      expect(h.payments.initialized, hasLength(2));
    });

    testWidgets('if the checkout cannot start, the request is still saved', (
      tester,
    ) async {
      final h = await _pump(tester);
      h.payments.initError = const PaymentException('paystack_error');
      await _startRide(tester);
      await _fillRide(tester);
      await _requestRide(tester);

      expect(h.requests.rows, hasLength(1));
      expect(h.checkoutsShown, 0);
      expect(find.textContaining("isn't responding"), findsOneWidget);
      expect(find.text('Pay R80'), findsOneWidget);
    });

    testWidgets('a payment under review tells the customer not to pay again', (
      tester,
    ) async {
      final h = await _pump(tester);
      h.payments.outcome = PaymentOutcome.review;
      await _startRide(tester);
      await _fillRide(tester);
      await _requestRide(tester);

      expect(find.text("We're checking your payment"), findsOneWidget);
      expect(find.textContaining("don't need to pay again"), findsOneWidget);
      expect(find.text('Pay R80'), findsNothing);
    });

    testWidgets('the webhook marking it paid updates the card on its own', (
      tester,
    ) async {
      final h = await _pump(tester);
      h.checkout = CheckoutResult.cancelled;
      h.payments.outcome = PaymentOutcome.unknown; // we couldn't confirm
      await _startRide(tester);
      await _fillRide(tester);
      await _requestRide(tester);
      expect(find.textContaining("couldn't confirm"), findsOneWidget);
      expect(_badge(tester), 'Unpaid');

      // Later, the server (webhook) records the payment; Realtime delivers it.
      h.requests.markPaid(orderId);
      await tester.pumpAndSettle();
      expect(_badge(tester), 'Paid');
    });
  });

  group('the rider arrives by itself (dev)', () {
    const orderId = 'order-abcdef12-0000-0000-0000-000000000000';

    testWidgets('a cash request starts the simulator with no tap', (
      tester,
    ) async {
      final h = await _pump(tester);
      await _startRide(tester);
      await _fillRide(tester);
      await _requestRide(tester, method: PaymentMethod.cash);
      expect(h.tracking.simulated, [(orderId, false)]);
    });

    testWidgets('a card request starts it once it is paid, not before', (
      tester,
    ) async {
      final h = await _pump(tester);
      h.checkout = CheckoutResult.cancelled;
      h.payments.outcome = PaymentOutcome.unpaid;
      await _startRide(tester);
      await _fillRide(tester);
      await _requestRide(tester);
      expect(h.tracking.simulated, isEmpty);

      h.requests.markPaid(orderId);
      await tester.pumpAndSettle();
      expect(h.tracking.simulated, [(orderId, false)]);
      h.requests.setOrder(orderId, status: 'accepted', provider: 'rider-1');
      await tester.pumpAndSettle();
      expect(h.tracking.simulated, hasLength(1), reason: 'only once');
    });

    testWidgets('orders that were already there are left alone', (
      tester,
    ) async {
      final h = Harness();
      h.requests.seed(method: PaymentMethod.cash);
      _tallPhone(tester);
      await tester.pumpWidget(_app(h));
      await tester.pumpAndSettle();
      expect(h.tracking.simulated, isEmpty);
    });
  });

  group('profile page', () {
    Future<Harness> openProfile(
      WidgetTester tester, {
      void Function(Harness h)? before,
    }) async {
      final h = await _pump(tester);
      before?.call(h);
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      return h;
    }

    String stat(WidgetTester tester, String key) => tester
        .widget<Text>(
          find
              .descendant(of: find.byKey(Key(key)), matching: find.byType(Text))
              .first,
        )
        .data!;

    String setup(WidgetTester tester) => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(const Key('setup-card')),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data)
        .join('|');

    /// Three errands: delivered, paid but cancelled, and never paid.
    void history(Harness h) {
      h.requests.seed(id: 'aaaaaaaa-0000-0000-0000-000000000001');
      h.requests.setOrder(
        'order-aaaaaaaa-0000-0000-0000-000000000001',
        status: 'completed',
        payment: PaymentStatus.paid,
        provider: 'rider-1',
        distanceM: 12400,
      );
      h.requests.seed(
        id: 'aaaaaaaa-0000-0000-0000-000000000002',
        delivery: 'Northgate, Randburg',
      );
      h.requests.setOrder(
        'order-aaaaaaaa-0000-0000-0000-000000000002',
        status: 'cancelled',
        payment: PaymentStatus.refundDue,
        distanceM: 9000,
      );
      h.requests.seed(id: 'aaaaaaaa-0000-0000-0000-000000000003');
    }

    testWidgets('the pass counts only what was actually delivered', (
      tester,
    ) async {
      await openProfile(tester, before: history);

      expect(stat(tester, 'stat-errands'), '1');
      expect(stat(tester, 'stat-km'), '12');
      expect(stat(tester, 'stat-riders'), '1');
      expect(find.text('R80 paid'), findsOneWidget);
    });

    testWidgets('payments list refunds but only total what was kept', (
      tester,
    ) async {
      await openProfile(tester, before: history);
      await tester.tap(find.byKey(const Key('tile-payments')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('paid-total'))).data,
        'R80',
      );
      expect(find.textContaining('Refund due'), findsOneWidget);
      expect(
        find.byKey(const Key('payment-aaaaaaaa-0000-0000-0000-000000000003')),
        findsNothing,
        reason: 'never paid',
      );
    });

    testWidgets('the setup card walks through what is missing', (tester) async {
      final h = await openProfile(tester);
      expect(setup(tester), '0/4|Finish setting up|Add your name');

      await tester.tap(find.byKey(const Key('setup-card')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'First name'),
        'Thabo',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email (optional)'),
        'thabo@example.com',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(setup(tester), '2/4|Finish setting up|Add a photo');

      h.nextPhoto = XFile.fromData(Uint8List.fromList([0xFF, 0xD8, 0xFF]));
      await tester.tap(find.byKey(const Key('setup-card')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();
      expect(h.profiles.photo, [0xFF, 0xD8, 0xFF]);
      expect(setup(tester), '3/4|Finish setting up|Save your home address');

      await tester.tap(find.byKey(const Key('setup-card')));
      await tester.pumpAndSettle();
      await _pickPlace(tester, 'Address', 'Cosmo', 'Cosmo City');
      await tester.tap(find.byKey(const Key('save-place')));
      await tester.pumpAndSettle();
      expect(h.saved.items.single.label, 'Home');
      expect(find.byKey(const Key('setup-card')), findsNothing);
    });

    testWidgets('backing out of the camera changes nothing; remove works', (
      tester,
    ) async {
      final h = await openProfile(tester);
      await tester.tap(find.byKey(const Key('profile-photo')));
      await tester.pumpAndSettle();
      expect(find.text('Remove photo'), findsNothing);
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      expect(h.profiles.user.profilePictureUrl, isNull);

      h.nextPhoto = XFile.fromData(Uint8List.fromList([0xFF, 0xD8, 0xFF]));
      await tester.tap(find.byKey(const Key('profile-photo')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      expect(h.profiles.user.profilePictureUrl, isNotNull);

      await tester.tap(find.byKey(const Key('profile-photo')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove photo'));
      await tester.pumpAndSettle();
      expect(h.profiles.user.profilePictureUrl, isNull);
    });

    testWidgets('places can be added under any name and removed', (
      tester,
    ) async {
      final h = await openProfile(tester);
      await tester.tap(find.byKey(const Key('tile-places')));
      await tester.pumpAndSettle();
      expect(find.text('Add home'), findsOneWidget);
      expect(find.text('Add work'), findsOneWidget);

      await tester.tap(find.byKey(const Key('add-place')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-place')));
      await tester.pumpAndSettle();
      expect(h.saved.items, isEmpty, reason: 'name and address are needed');

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name'),
        'Gogo',
      );
      await _pickPlace(tester, 'Address', 'Sandton', 'Sandton City');
      await tester.tap(find.byKey(const Key('save-place')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('place-Gogo')), findsOneWidget);

      await tester.tap(find.byTooltip('Remove Gogo'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Remove'));
      await tester.pumpAndSettle();
      expect(h.saved.items, isEmpty);
    });

    testWidgets('help answers and safety dials', (tester) async {
      final h = await openProfile(tester);
      await tester.tap(find.byKey(const Key('tile-help')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Can I cancel an errand?'));
      await tester.pumpAndSettle();
      expect(find.textContaining('until a rider accepts it'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('tile-safety')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('call-10111')));
      await tester.pumpAndSettle();
      expect(h.dialled, ['10111']);
    });

    test('photos are uploaded with the right type', () {
      expect(imageKind(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0])).$1, 'jpg');
      expect(imageKind(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47])).$1, 'png');
    });
  });

  group('android bottom bar', () {
    const bar = 48.0;
    const screen = 3200 / 3;

    /// A phone with a three-button bar along the bottom.
    Future<Harness> openApp(WidgetTester tester) async {
      tester.view.padding = const FakeViewPadding(bottom: bar * 3);
      tester.view.viewPadding = const FakeViewPadding(bottom: bar * 3);
      return _pump(tester);
    }

    void expectClearOfBar(WidgetTester tester, Finder scrollable, String page) {
      expect(
        tester.getRect(scrollable).bottom,
        lessThanOrEqualTo(screen - bar),
        reason: page,
      );
    }

    testWidgets('nothing scrolls into it on any page', (tester) async {
      final h = await openApp(tester);
      final strip = tester.getRect(find.byKey(const Key('bottom-bar-space')));
      expect(strip.top, closeTo(screen - bar, 0.01));
      expect(strip.bottom, closeTo(screen, 0.01));
      expectClearOfBar(
        tester,
        find.byKey(const Key('service-panel')),
        'home sheet',
      );

      h.requests.seed(id: 'abcdef12-0000-0000-0000-0000000000dd');
      await tester.pumpAndSettle();
      for (final tab in ['Activity', 'Profile']) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
        expectClearOfBar(tester, find.byType(ListView).last, tab);
      }

      await tester.tap(find.text('Activity'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Parcel'));
      await tester.pumpAndSettle();
      expectClearOfBar(tester, find.byType(ListView).last, 'order screen');
    });

    testWidgets('the strip gives way to the keyboard', (tester) async {
      await openApp(tester);
      // Android reports no bottom padding once the keyboard covers the bar.
      tester.view.padding = FakeViewPadding.zero;
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const Key('bottom-bar-space'))).height,
        0,
      );
    });
  });

  group('activity and rebooking', () {
    const requestId = 'abcdef12-0000-0000-0000-0000000000cc';
    const orderId = 'order-$requestId';

    /// A finished errand carried by Sipho, with Activity open.
    Future<Harness> openActivity(WidgetTester tester) async {
      final h = await _pump(tester);
      h.requests.riderNames['rider-1'] = const Rider(
        id: 'rider-1',
        firstName: 'Sipho',
      );
      h.requests.riderNames['rider-2'] = const Rider(
        id: 'rider-2',
        firstName: 'Thabo',
      );
      h.requests.seed(
        id: requestId,
        pickup: 'Cosmo City, Randburg',
        delivery: 'Sandton City, Sandton',
        lat: -25.9406,
        lng: 27.9686,
        deliveryLat: -26.1076,
        deliveryLng: 28.0567,
      );
      h.requests.setOrder(
        orderId,
        status: 'completed',
        payment: PaymentStatus.paid,
        provider: 'rider-1',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Activity'));
      await tester.pumpAndSettle();
      return h;
    }

    testWidgets('finished errands sit under Past with their date', (
      tester,
    ) async {
      await openActivity(tester);
      expect(find.text('Nothing on the go'), findsOneWidget);
      expect(find.text('Sandton City'), findsOneWidget);
      expect(find.text('Nov'), findsOneWidget);
      expect(find.text('17'), findsOneWidget);
      expect(find.text('R80 · Sipho'), findsOneWidget);

      await tester.tap(find.byKey(const Key('filter-receive')));
      await tester.pumpAndSettle();
      expect(find.text('Sandton City'), findsNothing);
      await tester.tap(find.byKey(const Key('filter-all')));
      await tester.pumpAndSettle();
      expect(find.text('Sandton City'), findsOneWidget);
    });

    testWidgets('rebooking asks the same rider and goes to payment', (
      tester,
    ) async {
      final h = await openActivity(tester);
      h.pricing.rebookCents = 9100;
      await tester.tap(find.byKey(const Key('rebook-$requestId')));
      await tester.pumpAndSettle();
      expect(find.textContaining("We'll ask Sipho first"), findsOneWidget);
      expect(
        find.text("Today's price is R91 (last time R80)."),
        findsOneWidget,
      );
      expect(h.requests.rebooked, isEmpty, reason: 'not until confirmed');

      await tester.tap(find.byKey(const Key('rebook-confirm')));
      await tester.pumpAndSettle();
      expect(h.requests.rebooked, [requestId]);
      expect(h.payments.initialized, hasLength(1));
      expect(find.text("We're asking Sipho first."), findsOneWidget);
      final copy = h.requests.rows.first;
      expect(copy.pickupAddress, 'Cosmo City, Randburg');
      expect(copy.deliveryAddress, 'Sandton City, Sandton');
      expect(copy.preferredProviderId, 'rider-1');
    });

    testWidgets('a rebooking can be paid in cash, and skips the checkout', (
      tester,
    ) async {
      final h = await openActivity(tester);
      await tester.tap(find.byKey(const Key('rebook-$requestId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rebook-method-cash')));
      await tester.pumpAndSettle();
      expect(find.text('Request · R80'), findsOneWidget);

      await tester.tap(find.byKey(const Key('rebook-confirm')));
      await tester.pumpAndSettle();
      expect(h.requests.rebookMethods, [PaymentMethod.cash]);
      expect(h.payments.initialized, isEmpty);
      expect(h.checkoutsShown, 0);
      // It is tracked on the home page.
      expect(find.byKey(const Key('order-card')), findsOneWidget);
      expect(find.text('Pay in cash'), findsOneWidget);
    });

    testWidgets('an old errand with no map locations explains itself', (
      tester,
    ) async {
      final h = await _pump(tester);
      h.requests.seed(id: requestId); // no coordinates, like early dev data
      h.requests.setOrder(
        orderId,
        status: 'completed',
        payment: PaymentStatus.paid,
        provider: 'rider-1',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Activity'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rebook-$requestId')));
      await tester.pumpAndSettle();
      expect(find.textContaining("can't be rebooked"), findsOneWidget);
      expect(find.byKey(const Key('rebook-confirm')), findsNothing);
      expect(h.requests.rebooked, isEmpty);
    });

    testWidgets('opening one shows the rider and can rebook', (tester) async {
      final h = await openActivity(tester);
      await tester.tap(find.text('Sandton City'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('order-headline'))).data,
        'Delivered',
      );
      expect(find.text('Sipho'), findsOneWidget);
      expect(find.byKey(const Key('rider-note')), findsNothing);

      await tester.tap(find.byKey(const Key('rebook-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rebook-confirm')));
      await tester.pumpAndSettle();
      expect(h.requests.rebooked, [requestId]);
    });

    testWidgets('says so when another rider takes a rebooking', (tester) async {
      final h = await openActivity(tester);
      const copyId = 'abcdef12-0000-0000-0000-0000000000dd';
      h.requests.seed(
        id: copyId,
        description: 'Again',
        preferred: 'rider-1',
        rebookedFrom: requestId,
      );
      h.requests.markPaid('order-$copyId');
      await tester.pumpAndSettle();
      expect(find.text('Asking Sipho first'), findsOneWidget);

      await tester.tap(find.text('Again'));
      await tester.pumpAndSettle();
      expect(find.text("We're asking Sipho first."), findsOneWidget);

      // The dev switch asks the simulator to treat Sipho as busy.
      final busy = find.byKey(const Key('preferred-busy-switch'));
      await tester.scrollUntilVisible(
        busy,
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(busy);
      await tester.pump();
      final run = find.byKey(const Key('simulate-button'));
      await tester.ensureVisible(run);
      await tester.tap(run);
      await tester.pumpAndSettle();
      expect(h.tracking.lastPreferredBusy, isTrue);

      h.requests.setOrder(
        'order-$copyId',
        status: 'accepted',
        provider: 'rider-2',
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).last, const Offset(0, 2000));
      await tester.pumpAndSettle();
      expect(
        find.text("Sipho wasn't available, so Thabo took it."),
        findsOneWidget,
      );
      expect(find.text('Thabo'), findsOneWidget);
    });
  });

  group('live order tracking', () {
    const requestId = 'abcdef12-0000-0000-0000-0000000000aa';
    const orderId = 'order-$requestId';

    /// Lets a stream update travel all the way to the screen. (pumpAndSettle
    /// can't be used while the banner's spinner is animating.)
    Future<void> flush(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump(const Duration(milliseconds: 20));
    }

    /// A paid order with a route, then the order screen open on it.
    Future<Harness> openPaidOrder(WidgetTester tester) async {
      final h = await _pump(tester);
      h.requests.seed(
        id: requestId,
        pickup: 'Cosmo City',
        delivery: 'Sandton City',
        lat: -25.9406,
        lng: 27.9686,
        deliveryLat: -26.1076,
        deliveryLng: 28.0567,
      );
      h.requests.markPaid(orderId);
      h.tracking.pushEvent(orderId, 'paid');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Activity'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Parcel'));
      await tester.pumpAndSettle();
      return h;
    }

    Future<Harness> openUnpaidOrder(WidgetTester tester) async {
      final h = await _pump(tester);
      h.requests.seed(
        id: requestId,
        lat: -25.9,
        lng: 28.0,
        deliveryLat: -26.1,
        deliveryLng: 28.1,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Activity'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Parcel'));
      await tester.pumpAndSettle();
      return h;
    }

    // The sheet builds a little beyond what is showing; look at all of it.
    Finder done(String status) => find.descendant(
      of: find.byKey(Key('timeline-$status'), skipOffstage: false),
      matching: find.byIcon(Icons.check_circle, skipOffstage: false),
      skipOffstage: false,
    );

    String badge(WidgetTester tester) => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(const Key('stage-badge')),
            matching: find.byType(Text),
          ),
        )
        .data!;

    /// The dev tools are at the bottom of the order screen.
    Future<void> showSimulator(WidgetTester tester) async {
      await tester.scrollUntilVisible(
        find.byKey(const Key('simulate-button')),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
    }

    String etaText(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const Key('eta-label'))).data!;

    testWidgets('a paid order shows as Paid, then follows the rider live', (
      tester,
    ) async {
      final h = await _pump(tester);
      h.requests.seed(id: requestId);
      h.requests.markPaid(orderId);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Activity'));
      await tester.pumpAndSettle();

      final chip = find.byKey(const Key('stage-chip'));
      String label() => tester
          .widget<Text>(find.descendant(of: chip, matching: find.byType(Text)))
          .data!;

      expect(label(), 'Paid');
      // No refresh, no navigation: just the server moving the order along.
      for (final (status, text) in [
        ('accepted', 'Accepted'),
        ('picked_up', 'Picked up'),
        ('on_the_way', 'On the way'),
      ]) {
        h.requests.setOrder(orderId, status: status);
        await flush(tester);
        expect(label(), text, reason: status);
      }

      // Once it arrives it moves down to Past, ready to rebook.
      h.requests.setOrder(orderId, status: 'delivered');
      await flush(tester);
      expect(chip, findsNothing);
      expect(find.text('Delivered'), findsOneWidget);
      expect(find.byKey(const Key('rebook-$requestId')), findsOneWidget);
    });

    testWidgets('order screen shows the timeline and fills it in live', (
      tester,
    ) async {
      final h = await openPaidOrder(tester);

      expect(badge(tester), 'Paid');
      expect(done('paid'), findsOneWidget);
      expect(done('accepted'), findsNothing);
      expect(find.text('Map preview unavailable'), findsOneWidget);

      h.requests.setOrder(orderId, status: 'accepted');
      h.tracking.pushEvent(orderId, 'accepted');
      await flush(tester);
      expect(badge(tester), 'Accepted');
      expect(done('accepted'), findsOneWidget);
      expect(done('picked_up'), findsNothing);

      for (final status in [
        'picked_up',
        'on_the_way',
        'delivered',
        'completed',
      ]) {
        h.requests.setOrder(orderId, status: status);
        h.tracking.pushEvent(orderId, status);
        await flush(tester);
      }
      for (final status in [
        'paid',
        'accepted',
        'picked_up',
        'on_the_way',
        'delivered',
        'completed',
      ]) {
        expect(done(status), findsOneWidget, reason: status);
      }
      expect(badge(tester), 'Completed');
    });

    testWidgets('the ETA is labelled approx. and follows the rider', (
      tester,
    ) async {
      final h = await openPaidOrder(tester);
      expect(find.text('Finding a rider near you...'), findsOneWidget);

      h.requests.setOrder(orderId, status: 'accepted');
      h.tracking.pushLocation(orderId, -25.9380, 27.9660);
      await flush(tester);
      final first = etaText(tester);
      expect(first, contains('from pickup'));
      expect(first, contains('approx.'));

      h.requests.setOrder(orderId, status: 'on_the_way');
      h.tracking.pushLocation(orderId, -26.0, 28.0);
      await flush(tester);
      final far = etaText(tester);
      expect(far, startsWith('Arriving in approx.'));

      h.tracking.pushLocation(orderId, -26.1070, 28.0560);
      await flush(tester);
      final near = etaText(tester);
      expect(near, isNot(far), reason: 'it follows the rider');
      expect(near, contains('1 min'));
    });

    testWidgets(
      'closing the order screen drops its subscriptions; reopening resumes',
      (tester) async {
        final h = await openPaidOrder(tester);
        expect(h.tracking.activeListeners, 2, reason: 'events + location');

        h.requests.setOrder(orderId, status: 'accepted');
        h.tracking.pushEvent(orderId, 'accepted');
        await flush(tester);

        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(h.tracking.activeListeners, 0, reason: 'nothing left running');

        // The order moved on while the screen was closed.
        h.requests.setOrder(orderId, status: 'picked_up');
        h.tracking.recordEvent(orderId, 'picked_up');

        await tester.tap(find.text('Parcel'));
        await tester.pumpAndSettle();
        expect(h.tracking.activeListeners, 2);
        expect(badge(tester), 'Picked up');
        expect(done('accepted'), findsOneWidget);
        expect(done('picked_up'), findsOneWidget, reason: 'refetched on open');
      },
    );

    testWidgets('offline shows Reconnecting..., and coming back refetches', (
      tester,
    ) async {
      final h = await openPaidOrder(tester);
      expect(find.byKey(const Key('reconnecting-banner')), findsNothing);
      final before = h.tracking.subscriptions;

      h.reachability.set(false);
      await flush(tester);
      expect(find.text('Reconnecting...'), findsOneWidget);

      // While offline the order moves; the live stream never hears about it.
      h.requests.setOrder(orderId, status: 'accepted');
      h.tracking.recordEvent(orderId, 'accepted');
      expect(done('accepted'), findsNothing);

      h.reachability.set(true);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reconnecting-banner')), findsNothing);
      expect(
        h.tracking.subscriptions,
        greaterThan(before),
        reason: 'resubscribed',
      );
      expect(done('accepted'), findsOneWidget, reason: 'caught up');
      expect(badge(tester), 'Accepted');
    });

    testWidgets('a broken stream shows Reconnecting... and retries itself', (
      tester,
    ) async {
      final h = await _pump(tester);
      h.requests.seed(
        id: requestId,
        lat: -25.9,
        lng: 28.0,
        deliveryLat: -26.1,
        deliveryLng: 28.1,
      );
      h.requests.markPaid(orderId);
      h.tracking.failNextEvents = true;
      await tester.pumpAndSettle();
      await tester.tap(find.text('Activity'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Parcel'));
      await flush(tester);
      await flush(tester);

      expect(find.text('Reconnecting...'), findsOneWidget);

      await tester.pump(
        OrderDetailScreen.retryEvery + const Duration(seconds: 1),
      );
      await flush(tester);
      expect(find.byKey(const Key('reconnecting-banner')), findsNothing);
    });

    testWidgets('a cancelled order ends the timeline in Cancelled', (
      tester,
    ) async {
      final h = await openUnpaidOrder(tester);
      h.requests.setOrder(orderId, status: 'cancelled');
      h.tracking.pushEvent(orderId, 'cancelled');
      await flush(tester);

      expect(badge(tester), 'Cancelled');
      expect(find.byKey(const Key('timeline-cancelled')), findsOneWidget);
      expect(find.byKey(const Key('eta-label')), findsNothing);
      expect(find.byKey(const Key('simulate-button')), findsNothing);
    });

    testWidgets('dev button simulates a paid order', (tester) async {
      final h = await openPaidOrder(tester);
      await showSimulator(tester);
      expect(find.text('Simulate rider (dev)'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('simulate-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('simulate-button')));
      await tester.pumpAndSettle();
      // The first start was automatic, when the order was paid.
      expect(h.tracking.simulated, [(orderId, false), (orderId, false)]);
      expect(find.textContaining('Simulation started'), findsOneWidget);
    });

    testWidgets('dev button on an unpaid order asks for a dev payment', (
      tester,
    ) async {
      final h = await openUnpaidOrder(tester);
      h.tracking.simulateError = const TrackingException('disabled');

      await showSimulator(tester);
      expect(find.text('Simulate payment + rider (dev)'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('simulate-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('simulate-button')));
      await tester.pumpAndSettle();
      expect(h.tracking.simulated, [(orderId, true)]);
      expect(find.textContaining('switched off on the server'), findsOneWidget);
    });
  });

  testWidgets('a pending request can be cancelled from Activity', (
    tester,
  ) async {
    final h = await _pump(tester);
    h.requests.seed(id: 'abcdef12-0000-0000-0000-000000000001');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel request'));
    await tester.pumpAndSettle();

    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    expect(find.textContaining('Pay R'), findsNothing, reason: 'cancelled');
  });

  testWidgets('Pay now in Activity opens checkout for an unpaid order', (
    tester,
  ) async {
    final h = await _pump(tester);
    h.requests.seed(id: 'abcdef12-0000-0000-0000-000000000002', cents: 12000);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    expect(find.text('Unpaid'), findsOneWidget);
    await tester.tap(find.text('Pay R120'));
    await tester.pumpAndSettle();

    expect(h.payments.initialized, [
      'order-abcdef12-0000-0000-0000-000000000002',
    ]);
    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('Pay R120'), findsNothing);
  });

  testWidgets('custom shows a coming soon alert', (tester) async {
    await _pump(tester);
    await tester.ensureVisible(find.text('Custom'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    expect(find.textContaining('coming soon'), findsWidgets);
  });

  testWidgets('profile shows details, edits them, and logs out', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();

    expect(find.text('+27 82 123 4567'), findsOneWidget);
    expect(find.text('Hello there'), findsOneWidget);

    await tester.tap(find.byKey(const Key('personal-details')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'First name'),
      'Thabo',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email (optional)'),
      'not-an-email',
    );
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Enter a valid email address'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email (optional)'),
      'thabo@example.com',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Thabo'), findsOneWidget);
    expect(find.text('thabo@example.com'), findsOneWidget);

    await tester.ensureVisible(find.text('Log out'));
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Log out').last);
    await tester.pumpAndSettle();
    expect(find.text("What's your number?"), findsOneWidget);
  });
}
