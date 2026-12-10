import 'package:flutter/material.dart';

/// How the customer pays for an errand.
enum PaymentMethod {
  card('card', 'Card', 'Pay now with your card', Icons.credit_card_rounded),
  cash(
    'cash',
    'Cash',
    'Pay your rider when it arrives',
    Icons.payments_rounded,
  );

  const PaymentMethod(this.dbValue, this.label, this.hint, this.icon);

  final String dbValue;
  final String label;
  final String hint;
  final IconData icon;

  static PaymentMethod parse(String? value) => PaymentMethod.values.firstWhere(
    (m) => m.dbValue == value,
    orElse: () => PaymentMethod.card,
  );
}
