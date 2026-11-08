import 'dart:async';

import 'package:erundz/data/auth_repository.dart';
import 'package:erundz/data/profile_repository.dart';
import 'package:erundz/data/promotion_repository.dart';
import 'package:erundz/data/request_repository.dart';
import 'package:erundz/main.dart';
import 'package:erundz/models/errand_request.dart';
import 'package:erundz/models/order_model.dart';
import 'package:erundz/models/promotion_model.dart';
import 'package:erundz/models/request_model.dart';
import 'package:erundz/models/user_model.dart';
import 'package:erundz/providers/auth_provider.dart';
import 'package:erundz/providers/promotion_provider.dart';
import 'package:erundz/providers/request_provider.dart';
import 'package:erundz/providers/user_provider.dart';
import 'package:erundz/utils/phone.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAuth implements AuthRepository {
  FakeAuth({String? userId}) : _userId = userId; // ignore: prefer_initializing_formals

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
  );
}

class FakeRequests implements RequestRepository {
  final rows = <ErrandRequest>[];
  final _changes = StreamController<void>.broadcast();

  /// Seeds a row the way a server insert would: listeners are notified.
  void add(ErrandRequest request) {
    rows.add(request);
    _changes.add(null);
  }

  @override
  Stream<List<ErrandRequest>> watchRequests(String userId) async* {
    yield List.of(rows);
    await for (final _ in _changes.stream) {
      yield List.of(rows);
    }
  }

  @override
  Stream<List<OrderModel>> watchOrders(String userId) =>
      Stream.value(const <OrderModel>[]);

  @override
  Future<ErrandRequest> create(RequestModel request) async {
    final created = ErrandRequest(
      id: 'abcdef12-0000-0000-0000-000000000000',
      serviceType: request.dbServiceType,
      requestType: request.dbRequestType,
      pickupAddress: request.pickup,
      deliveryAddress: request.delivery,
      description: request.description,
      specialInstructions: request.hasInstructions
          ? request.instructions
          : null,
      budget: request.budget.toDouble(),
      status: RequestStatus.pending,
      createdAt: DateTime(2026, 10, 12, 9, 30),
    );
    rows.insert(0, created);
    _changes.add(null);
    return created;
  }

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
      budget: r.budget,
      status: RequestStatus.cancelled,
      createdAt: r.createdAt,
    );
    _changes.add(null);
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

void _tallPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 3200);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<FakeRequests> _pump(
  WidgetTester tester, {
  bool signedIn = true,
  List<Promotion> promos = const [_promo],
  FakeAuth? auth,
  bool devAuth = false,
}) async {
  _tallPhone(tester);
  final requests = FakeRequests();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        devAuthActiveProvider.overrideWithValue(devAuth),
        authProvider.overrideWithValue(
          auth ?? FakeAuth(userId: signedIn ? 'user-1' : null),
        ),
        profileRepositoryProvider.overrideWithValue(FakeProfiles()),
        requestRepositoryProvider.overrideWithValue(requests),
        promotionRepositoryProvider.overrideWithValue(FakePromos(promos)),
      ],
      child: const ErundzApp(),
    ),
  );
  await tester.pumpAndSettle();
  return requests;
}

void main() {
  group('phone normalisation', () {
    test('accepts common South African formats', () {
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

  testWidgets('dev-mode notice shows only when dev auth is active', (
    tester,
  ) async {
    await _pump(tester, signedIn: false);
    expect(find.byKey(const Key('dev-mode-notice')), findsNothing);

    await _pump(tester, signedIn: false, devAuth: true);
    expect(find.byKey(const Key('dev-mode-notice')), findsOneWidget);
    expect(find.textContaining('any 6-digit code'), findsOneWidget);
  });

  testWidgets('signed out: login, then OTP signs in to the app', (
    tester,
  ) async {
    final auth = FakeAuth();
    await _pump(tester, auth: auth);

    expect(find.text('What\'s your number?'), findsOneWidget);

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
    expect(find.text('Enter your code'), findsOneWidget);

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
    expect(find.byIcon(Icons.menu_rounded), findsNothing);
  });

  testWidgets('home collapses the promo when there are none', (tester) async {
    await _pump(tester, promos: const []);
    expect(find.text('Weekly Special'), findsNothing);
    expect(find.text('Send'), findsWidgets);
  });

  testWidgets('send form validates, saves, confirms and shows in Activity', (
    tester,
  ) async {
    final requests = await _pump(tester);

    await tester.tap(find.text('Send').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Confirm request'));
    await tester.pump();
    expect(find.text('Please enter a pickup address'), findsOneWidget);
    expect(requests.rows, isEmpty);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Pickup address'),
      'Cosmo City',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Delivery address'),
      'Sandton',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Item description'),
      'Groceries',
    );
    await tester.ensureVisible(find.text('Confirm request'));
    await tester.tap(find.text('Confirm request'));
    await tester.pumpAndSettle();

    expect(requests.rows, hasLength(1));
    expect(requests.rows.single.serviceType, 'instant_courier');
    expect(find.text('Request sent!'), findsOneWidget);
    expect(find.textContaining('Request #ABCDEF12'), findsOneWidget);
    final pay = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Pay R80'),
    );
    expect(pay.onPressed, isNull, reason: 'payments are Stage 3');

    await tester.ensureVisible(find.text('View in Activity'));
    await tester.tap(find.text('View in Activity'));
    await tester.pumpAndSettle();
    expect(find.text('Instant Courier'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
  });

  testWidgets('instructions make it a personal convenience request', (
    tester,
  ) async {
    final requests = await _pump(tester);
    await tester.tap(find.text('Receive').first);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Where to pick up'),
      'Clicks Rosebank',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Delivery address'),
      'Sandton',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Item description'),
      'Prescription',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Special instructions (optional)'),
      'Inspect it first',
    );
    await tester.ensureVisible(find.text('Confirm request'));
    await tester.tap(find.text('Confirm request'));
    await tester.pumpAndSettle();

    expect(requests.rows.single.serviceType, 'personal_convenience');
    expect(requests.rows.single.requestType, 'receive');
    expect(requests.rows.single.specialInstructions, 'Inspect it first');
  });

  testWidgets('a pending request can be cancelled from Activity', (
    tester,
  ) async {
    final requests = await _pump(tester);
    requests.add(
      ErrandRequest(
        id: 'abcdef12-0000-0000-0000-000000000001',
        serviceType: 'instant_courier',
        requestType: 'send',
        pickupAddress: 'A',
        deliveryAddress: 'B',
        description: 'Parcel',
        budget: 50,
        status: RequestStatus.pending,
        createdAt: DateTime(2026, 10, 12),
      ),
    );

    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel request'));
    await tester.pumpAndSettle();

    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
  });

  testWidgets('custom shows a coming soon alert', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('Custom').first);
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
    expect(find.text('Not set'), findsWidgets);

    await tester.tap(find.text('Edit details'));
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
    expect(find.text('What\'s your number?'), findsOneWidget);
  });
}
