import 'package:flutter/material.dart';

import '../utils/app_theme.dart';
import 'payment_method.dart';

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
/// completed (a cash order starts at `requested` instead of `paid`). `unpaid`,
/// `cancelled` and `refundDue` sit outside it.
enum OrderStage {
  unpaid('Unpaid', AppColors.amber),
  requested('Requested', AppColors.text),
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

  /// A card order's steps; a cash order's are [cashFlow].
  static const flow = [
    paid,
    accepted,
    pickedUp,
    onTheWay,
    delivered,
    completed,
  ];

  static const cashFlow = [
    requested,
    accepted,
    pickedUp,
    onTheWay,
    delivered,
    completed,
  ];

  /// The `order_events.status` that records reaching this stage.
  String? get eventStatus => switch (this) {
    requested => 'placed',
    paid => 'paid',
    accepted => 'accepted',
    pickedUp => 'picked_up',
    onTheWay => 'on_the_way',
    delivered => 'delivered',
    completed => 'completed',
    cancelled => 'cancelled',
    _ => null,
  };

  /// Position in [flow] (or [cashFlow], which lines up with it), or -1 when
  /// outside it.
  int get flowIndex => this == requested ? 0 : flow.indexOf(this);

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
    this.paymentMethod = PaymentMethod.card,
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
    paymentMethod: PaymentMethod.parse(json['payment_method'] as String?),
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
  final PaymentMethod paymentMethod;

  bool get isCash => paymentMethod == PaymentMethod.cash;
  bool get isPaid => paymentStatus == PaymentStatus.paid;
  bool get isCancelled => status == 'cancelled';

  /// Can still be paid by card: not paid yet, not cancelled, not a cash order.
  bool get canPay =>
      !isCash && paymentStatus == PaymentStatus.pending && !isCancelled;

  /// What to show next to the price: paid, unpaid, or how the cash goes.
  String get paymentLabel =>
      isCash ? (isPaid ? 'Paid in cash' : 'Pay in cash') : paymentStatus.label;

  /// The order's own steps, as the timeline lists them.
  List<OrderStage> get flow => isCash ? OrderStage.cashFlow : OrderStage.flow;

  OrderStage get stage {
    if (isCancelled) {
      return paymentStatus == PaymentStatus.refundDue
          ? OrderStage.refundDue
          : OrderStage.cancelled;
    }
    if (!isPaid && !isCash) return OrderStage.unpaid;
    return switch (status) {
      'accepted' => OrderStage.accepted,
      'picked_up' => OrderStage.pickedUp,
      'on_the_way' => OrderStage.onTheWay,
      'delivered' => OrderStage.delivered,
      'completed' => OrderStage.completed,
      _ => isCash ? OrderStage.requested : OrderStage.paid,
    };
  }
}
