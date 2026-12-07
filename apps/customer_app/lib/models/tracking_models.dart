/// One step in an order's history (a row of `order_events`).
class OrderEvent {
  const OrderEvent({required this.status, required this.createdAt});

  factory OrderEvent.fromJson(Map<String, dynamic> json) => OrderEvent(
    status: json['status'] as String,
    createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
  );

  /// `paid`, `accepted`, `picked_up`, `on_the_way`, `delivered`, `completed`
  /// or `cancelled`.
  final String status;
  final DateTime createdAt;
}

/// The provider's latest position for an order (a row of `provider_locations`).
class ProviderLocation {
  const ProviderLocation({
    required this.orderId,
    required this.providerId,
    required this.lat,
    required this.lng,
    required this.updatedAt,
    this.heading,
  });

  factory ProviderLocation.fromJson(Map<String, dynamic> json) =>
      ProviderLocation(
        orderId: json['order_id'] as String,
        providerId: json['provider_id'] as String,
        lat: (json['lat'] as num).toDouble(),
        lng: (json['lng'] as num).toDouble(),
        heading: (json['heading'] as num?)?.toDouble(),
        updatedAt: DateTime.parse(json['updated_at'] as String).toLocal(),
      );

  final String orderId;
  final String providerId;
  final double lat;
  final double lng;

  /// Direction of travel in degrees, 0 = north.
  final double? heading;
  final DateTime updatedAt;
}
