import 'package:flutter/material.dart';

import '../utils/app_theme.dart';
import 'payment_method.dart';
import 'place_selection.dart';

enum ServiceType {
  send(
    label: 'Send',
    asset: 'assets/send_white_avatar.png',
    accent: Colors.white,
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
    accent: Colors.white,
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
    required this.budgetCents,
    this.quoteId,
    this.pickupPlace,
    this.deliveryPlace,
    this.instructions = '',
    this.storeName = '',
    this.paymentMethod = PaymentMethod.card,
  });

  final ServiceType service;
  final String pickup;
  final String delivery;
  final String description;

  /// Price in cents as shown to the customer. The database takes the real
  /// amount from [quoteId]; this is never sent.
  final int budgetCents;

  /// The server's price for this trip.
  final String? quoteId;

  /// Set when the customer picked a suggestion; carries the coordinates.
  final PlaceSelection? pickupPlace;
  final PlaceSelection? deliveryPlace;

  /// Specific instructions ("inspect it, deliver to office"). A non-empty value
  /// turns a Send/Receive errand into a Personal Convenience order.
  final String instructions;

  /// Shopper flow only.
  final String storeName;

  final PaymentMethod paymentMethod;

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
    'pickup_address': pickupPlace?.address ?? pickup,
    'pickup_lat': pickupPlace?.lat,
    'pickup_lng': pickupPlace?.lng,
    'delivery_address': deliveryPlace?.address ?? delivery,
    'delivery_lat': deliveryPlace?.lat,
    'delivery_lng': deliveryPlace?.lng,
    'description': description,
    'special_instructions': hasInstructions ? instructions.trim() : null,
    'quote_id': quoteId,
    'payment_method': paymentMethod.dbValue,
  };
}
