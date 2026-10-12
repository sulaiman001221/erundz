/// A row of the `orders` table. Orders are created server-side when a provider
/// accepts a request, so in Stage 2 there are none yet; the app only reads them.
class OrderModel {
  const OrderModel({
    required this.id,
    required this.requestId,
    required this.status,
    required this.paymentStatus,
    required this.customerAmount,
  });

  factory OrderModel.fromJson(Map<String, dynamic> json) => OrderModel(
    id: json['id'] as String,
    requestId: json['request_id'] as String,
    status: json['status'] as String,
    paymentStatus: json['payment_status'] as String,
    customerAmount: (json['customer_amount'] as num).toDouble(),
  );

  final String id;
  final String requestId;
  final String status;
  final String paymentStatus;
  final double customerAmount;

  bool get isPaid => paymentStatus == 'paid';
}
