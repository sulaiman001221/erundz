import 'package:flutter/material.dart';

import '../utils/app_theme.dart';
import '../utils/money.dart';

enum RequestStatus {
  pending('pending', 'Pending', AppColors.amber),
  accepted('accepted', 'Accepted', AppColors.text),
  inProgress('in_progress', 'In progress', AppColors.text),
  completed('completed', 'Completed', AppColors.green),
  cancelled('cancelled', 'Cancelled', AppColors.red);

  const RequestStatus(this.dbValue, this.label, this.color);

  final String dbValue;
  final String label;
  final Color color;

  static RequestStatus parse(String? value) => RequestStatus.values.firstWhere(
    (s) => s.dbValue == value,
    orElse: () => RequestStatus.pending,
  );
}

/// A row of the `requests` table: what the customer asked for and where it is.
class ErrandRequest {
  const ErrandRequest({
    required this.id,
    required this.serviceType,
    required this.requestType,
    required this.pickupAddress,
    required this.deliveryAddress,
    required this.description,
    required this.budgetCents,
    required this.status,
    required this.createdAt,
    this.specialInstructions,
    this.pickupLat,
    this.pickupLng,
    this.deliveryLat,
    this.deliveryLng,
  });

  factory ErrandRequest.fromJson(Map<String, dynamic> json) => ErrandRequest(
    id: json['id'] as String,
    serviceType: json['service_type'] as String,
    requestType: json['request_type'] as String,
    pickupAddress: json['pickup_address'] as String,
    deliveryAddress: json['delivery_address'] as String,
    description: json['description'] as String,
    specialInstructions: json['special_instructions'] as String?,
    budgetCents: (json['budget_cents'] as num).toInt(),
    status: RequestStatus.parse(json['status'] as String?),
    createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
    pickupLat: (json['pickup_lat'] as num?)?.toDouble(),
    pickupLng: (json['pickup_lng'] as num?)?.toDouble(),
    deliveryLat: (json['delivery_lat'] as num?)?.toDouble(),
    deliveryLng: (json['delivery_lng'] as num?)?.toDouble(),
  );

  final String id;
  final String serviceType;
  final String requestType;
  final String pickupAddress;
  final String deliveryAddress;
  final String description;
  final String? specialInstructions;
  final int budgetCents;
  final RequestStatus status;
  final DateTime createdAt;
  final double? pickupLat;
  final double? pickupLng;
  final double? deliveryLat;
  final double? deliveryLng;

  /// Short, human-friendly reference, e.g. `A1B2C3D4`.
  String get shortId => id.replaceAll('-', '').substring(0, 8).toUpperCase();

  String get displayId => 'Request #$shortId';

  bool get canCancel => status == RequestStatus.pending;

  bool get hasInstructions =>
      specialInstructions != null && specialInstructions!.trim().isNotEmpty;

  bool get hasRoute =>
      pickupLat != null &&
      pickupLng != null &&
      deliveryLat != null &&
      deliveryLng != null;

  String get categoryLabel => switch (serviceType) {
    'instant_courier' => 'Instant Courier',
    'personal_convenience' => 'Personal Convenience',
    'personal_shop' => 'Personal Shop',
    _ => 'Custom',
  };

  String get budgetLabel => formatRand(budgetCents);
}
