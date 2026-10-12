import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:erundz/main.dart';
import 'package:erundz/providers/promotion_provider.dart';

void _tallPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 3200);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('home shows the four services, a promo, no drawer', (tester) async {
    _tallPhone(tester);
    await tester.pumpWidget(const ProviderScope(child: ErundzApp()));
    await tester.pump();

    expect(find.text('Pick a service'), findsOneWidget);
    for (final label in ['Send', 'Receive', 'Shopper', 'Custom']) {
      expect(find.text(label), findsWidgets);
    }
    expect(find.text('Weekly Special'), findsOneWidget);
    expect(find.textContaining('Order #'), findsNothing);
    expect(find.byIcon(Icons.menu_rounded), findsNothing);
  });

  testWidgets('send form validates, then confirms', (tester) async {
    _tallPhone(tester);

    await tester.pumpWidget(const ProviderScope(child: ErundzApp()));
    await tester.tap(find.text('Send').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Confirm request'));
    await tester.pump();
    expect(find.text('Please enter a pickup address'), findsOneWidget);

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

    expect(find.text('Request sent!'), findsOneWidget);
    expect(find.textContaining('Order #1006'), findsOneWidget);
  });

  testWidgets('home collapses the promo when there are none', (tester) async {
    _tallPhone(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [promotionsProvider.overrideWithValue(const [])],
        child: const ErundzApp(),
      ),
    );
    expect(find.text('Weekly Special'), findsNothing);
    expect(find.text('Send'), findsWidgets);
  });

  testWidgets('custom shows a coming soon alert', (tester) async {
    _tallPhone(tester);
    await tester.pumpWidget(const ProviderScope(child: ErundzApp()));
    await tester.tap(find.text('Custom').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('coming soon'), findsWidgets);
  });
}
