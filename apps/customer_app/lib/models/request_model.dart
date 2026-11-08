import 'package:flutter/material.dart';

import '../utils/app_theme.dart';

enum ServiceType {
  send(
    label: 'Send',
    asset: 'assets/send_white_avatar.png',
    accent: AppColors.text,
    available: true,
  ),
  receive(
    label: 'Receive',
    asset: 'assets/receive_white_avatar.png',
    accent: AppColors.gray,
    available: true,
  ),
  shopper(
    label: 'Shopper',
    asset: 'assets/shopper_white_avatar.png',
    accent: AppColors.text,
    available: false,
  ),
  custom(
    label: 'Custom',
    asset: 'assets/custom_white_avatar.png',
    accent: AppColors.gray,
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

  /// `requests.request_type`.
  String get dbRequestType => switch (service) {
    ServiceType.send => 'send',
    ServiceType.receive => 'receive',
    ServiceType.shopper => 'shop',
    ServiceType.custom => 'custom',
  };

  /// `requests.service_type`. Instructions turn a courier errand into a
  /// Personal Convenience order.
  String get dbServiceType => switch (service) {
    ServiceType.send || ServiceType.receive =>
      hasInstructions ? 'personal_convenience' : 'instant_courier',
    ServiceType.shopper => 'personal_shop',
    ServiceType.custom => 'custom',
  };

  /// Insert payload. `customer_id` is filled by the database (`auth.uid()`),
  /// and status/provider can't be set by the client at all.
  Map<String, dynamic> toInsertJson() => {
    'service_type': dbServiceType,
    'request_type': dbRequestType,
    'pickup_address': pickup,
    'delivery_address': delivery,
    'description': description,
    'special_instructions': hasInstructions ? instructions.trim() : null,
    'budget': budget,
  };
}
