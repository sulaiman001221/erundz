import 'package:flutter/material.dart';

import '../utils/app_theme.dart';

enum OrderStatus {
  pending('Pending', AppColors.amber),
  inProgress('In progress', AppColors.purple),
  completed('Completed', AppColors.green),
  cancelled('Cancelled', AppColors.red);

  const OrderStatus(this.label, this.color);

  final String label;
  final Color color;
}

class OrderModel {
  const OrderModel({
    required this.id,
    required this.category,
    required this.from,
    required this.to,
    required this.status,
    required this.budget,
    this.rating,
  });

  final int id;

  /// "Instant Courier", "Personal Convenience", "Personal Shop", ...
  final String category;
  final String from;
  final String to;
  final OrderStatus status;
  final int budget;
  final double? rating;

  String get displayId => 'Order #$id';
}
