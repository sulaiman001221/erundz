import 'package:supabase_flutter/supabase_flutter.dart';

/// A Paystack checkout the server has prepared for one order.
class PaymentSession {
  const PaymentSession({
    required this.authorizationUrl,
    required this.reference,
    required this.callbackUrl,
  });

  final String authorizationUrl;
  final String reference;

  /// Paystack sends the browser here when checkout ends. The app intercepts
  /// it and never actually loads it.
  final String callbackUrl;
}

/// What the server found when it asked Paystack about a charge.
enum PaymentOutcome {
  /// Verified with Paystack and recorded in the database.
  paid,

  /// Not charged (cancelled or abandoned). The order stays unpaid.
  unpaid,

  /// Paystack declined it.
  failed,

  /// Charged, but something needs a person to look (amount mismatch, double
  /// charge, cancelled order). The customer is told we're checking.
  review,

  /// We couldn't reach the server to find out. If they did pay, the webhook
  /// will still mark it paid.
  unknown,
}

class PaymentException implements Exception {
  const PaymentException(this.code, [this.message]);

  /// Server error code, e.g. `already_paid`, `order_cancelled`, `paystack_error`.
  final String code;
  final String? message;

  @override
  String toString() => 'PaymentException($code)';
}

abstract class PaymentRepository {
  /// Asks the server to start a checkout for [orderId]. The server reads the
  /// price from the database; the app never sends an amount.
  Future<PaymentSession> initialize(String orderId);

  /// Asks the server to confirm [reference] with Paystack.
  Future<PaymentOutcome> verify(String reference);
}

class SupabasePaymentRepository implements PaymentRepository {
  SupabasePaymentRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<PaymentSession> initialize(String orderId) async {
    final data = await _call('initialize-payment', {'order_id': orderId});
    final url = data['authorization_url'];
    final reference = data['reference'];
    final callback = data['callback_url'];
    if (url is! String || reference is! String || callback is! String) {
      throw const PaymentException('bad_response');
    }
    return PaymentSession(
      authorizationUrl: url,
      reference: reference,
      callbackUrl: callback,
    );
  }

  @override
  Future<PaymentOutcome> verify(String reference) async {
    final data = await _call('verify-payment', {'reference': reference});
    return switch (data['status']) {
      'paid' => PaymentOutcome.paid,
      'unpaid' => PaymentOutcome.unpaid,
      'failed' => PaymentOutcome.failed,
      'review' => PaymentOutcome.review,
      _ => PaymentOutcome.unknown,
    };
  }

  Future<Map<String, dynamic>> _call(
    String function,
    Map<String, dynamic> body,
  ) async {
    try {
      final res = await _client.functions.invoke(function, body: body);
      final data = res.data;
      if (data is Map<String, dynamic>) return data;
      throw const PaymentException('bad_response');
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map && details['error'] is String
          ? details['error'] as String
          : 'http_${e.status}';
      final message = details is Map && details['message'] is String
          ? details['message'] as String
          : null;
      throw PaymentException(code, message);
    }
  }
}
