import 'package:flutter/material.dart';

import '../utils/app_theme.dart';

enum ServiceType {
  send(
    label: 'Send',
    asset: 'assets/send_avatar.png',
    accent: AppColors.indigo,
    available: true,
  ),
  receive(
    label: 'Receive',
    asset: 'assets/receive_avatar.png',
    accent: AppColors.teal,
    available: true,
  ),
  shopper(
    label: 'Shopper',
    asset: 'assets/shopper_avatar.png',
    accent: AppColors.indigo,
    available: false,
  ),
  custom(
    label: 'Custom',
    asset: 'assets/custom_avatar.png',
    accent: AppColors.teal,
    available: false,
  );

  const ServiceType({
    required this.label,
    required this.asset,
    required this.accent,
    required this.available,
  });

  final String label;
  final String asset;
  final Color accent;

  /// Send/Receive are live in the MVP; Shopper/Custom are placeholders.
  final bool available;
}

class RequestModel {
  const RequestModel({
    required this.service,
    required this.pickup,
    required this.delivery,
    required this.description,
    required this.budget,
    this.instructions = '',
    this.storeName = '',
  });

  final ServiceType service;
  final String pickup;
  final String delivery;
  final String description;
  final int budget;

  /// Specific instructions ("inspect it, deliver to office"). A non-empty value
  /// turns a Send/Receive errand into a Personal Convenience order.
  final String instructions;

  /// Shopper flow only.
  final String storeName;

  bool get hasInstructions => instructions.trim().isNotEmpty;
}
