import 'package:flutter/material.dart';

import '../utils/app_theme.dart';

enum PaymentStatus {
  pending('pending', 'Unpaid', AppColors.amber),
  paid('paid', 'Paid', AppColors.green),
  refundDue('refund_due', 'Refund due', AppColors.red),
  refunded('refunded', 'Refunded', AppColors.gray);

  const PaymentStatus(this.dbValue, this.label, this.color);

  final String dbValue;
  final String label;
  final Color color;

  static PaymentStatus parse(String? value) => PaymentStatus.values.firstWhere(
    (s) => s.dbValue == value,
    orElse: () => PaymentStatus.pending,
  );
}

/// A row of the `orders` table. One is created with every request; the
/// customer pays it, and a provider is assigned later (Stage 4). Amounts are
/// integer cents.
class OrderModel {
  const OrderModel({
    required this.id,
    required this.requestId,
    required this.status,
    required this.paymentStatus,
    required this.customerAmountCents,
  });

  factory OrderModel.fromJson(Map<String, dynamic> json) => OrderModel(
    id: json['id'] as String,
    requestId: json['request_id'] as String,
    status: json['status'] as String,
    paymentStatus: PaymentStatus.parse(json['payment_status'] as String?),
    customerAmountCents: (json['customer_amount'] as num).toInt(),
  );

  final String id;
  final String requestId;
  final String status;
  final PaymentStatus paymentStatus;
  final int customerAmountCents;

  bool get isPaid => paymentStatus == PaymentStatus.paid;
  bool get isCancelled => status == 'cancelled';

  /// Can still be paid: not paid yet and not cancelled.
  bool get canPay => paymentStatus == PaymentStatus.pending && !isCancelled;
}
