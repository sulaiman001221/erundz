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

/// Where an order is, in one value: the badge the customer sees.
///
/// The happy path is [flow]: paid, accepted, picked up, on the way, delivered,
/// completed. `unpaid`, `cancelled` and `refundDue` sit outside it.
enum OrderStage {
  unpaid('Unpaid', AppColors.amber),
  paid('Paid', AppColors.green),
  accepted('Accepted', AppColors.text),
  pickedUp('Picked up', AppColors.text),
  onTheWay('On the way', AppColors.text),
  delivered('Delivered', AppColors.green),
  completed('Completed', AppColors.green),
  cancelled('Cancelled', AppColors.red),
  refundDue('Refund due', AppColors.red);

  const OrderStage(this.label, this.color);

  final String label;
  final Color color;

  static const flow = [
    paid,
    accepted,
    pickedUp,
    onTheWay,
    delivered,
    completed,
  ];

  /// The `order_events.status` that records reaching this stage.
  String? get eventStatus => switch (this) {
    paid => 'paid',
    accepted => 'accepted',
    pickedUp => 'picked_up',
    onTheWay => 'on_the_way',
    delivered => 'delivered',
    completed => 'completed',
    cancelled => 'cancelled',
    _ => null,
  };

  /// Position in [flow], or -1 when outside it.
  int get flowIndex => flow.indexOf(this);

  /// Nothing more will happen: it can be rebooked.
  bool get isFinished =>
      this == delivered ||
      this == completed ||
      this == cancelled ||
      this == refundDue;

  /// A rider is assigned and the job isn't finished.
  bool get riderActive =>
      this == accepted || this == pickedUp || this == onTheWay;
}

/// A row of the `orders` table. One is created with every request; the
/// customer pays it, then a provider is assigned and moves it along. Amounts
/// are integer cents.
class OrderModel {
  const OrderModel({
    required this.id,
    required this.requestId,
    required this.status,
    required this.paymentStatus,
    required this.customerAmountCents,
    this.providerId,
    this.routePolyline,
    this.routeDistanceM,
  });

  factory OrderModel.fromJson(Map<String, dynamic> json) => OrderModel(
    id: json['id'] as String,
    requestId: json['request_id'] as String,
    status: json['status'] as String,
    paymentStatus: PaymentStatus.parse(json['payment_status'] as String?),
    customerAmountCents: (json['customer_amount'] as num).toInt(),
    providerId: json['provider_id'] as String?,
    routePolyline: json['route_polyline'] as String?,
    routeDistanceM: (json['route_distance_m'] as num?)?.toInt(),
  );

  final String id;
  final String requestId;

  /// `pending`, `accepted`, `picked_up`, `on_the_way`, `delivered`,
  /// `completed` or `cancelled`.
  final String status;
  final PaymentStatus paymentStatus;
  final int customerAmountCents;
  final String? providerId;

  /// The road from pickup to delivery (encoded polyline), once worked out.
  final String? routePolyline;

  /// Length of that road, once known.
  final int? routeDistanceM;

  bool get isPaid => paymentStatus == PaymentStatus.paid;
  bool get isCancelled => status == 'cancelled';

  /// Can still be paid: not paid yet and not cancelled.
  bool get canPay => paymentStatus == PaymentStatus.pending && !isCancelled;

  OrderStage get stage {
    if (isCancelled) {
      return paymentStatus == PaymentStatus.refundDue
          ? OrderStage.refundDue
          : OrderStage.cancelled;
    }
    if (!isPaid) return OrderStage.unpaid;
    return switch (status) {
      'accepted' => OrderStage.accepted,
      'picked_up' => OrderStage.pickedUp,
      'on_the_way' => OrderStage.onTheWay,
      'delivered' => OrderStage.delivered,
      'completed' => OrderStage.completed,
      _ => OrderStage.paid,
    };
  }
}
