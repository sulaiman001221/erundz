import '../data/payment_repository.dart';

/// Plain-language line for what happened after the checkout page closed.
/// Null when there's nothing to say (it worked).
String? paymentOutcomeMessage(PaymentOutcome outcome) => switch (outcome) {
  PaymentOutcome.paid => null,
  PaymentOutcome.unpaid =>
    "Payment wasn't completed, so you haven't been charged. "
        'You can try again now or pay later from Activity.',
  PaymentOutcome.failed =>
    'Your payment was declined, so you haven\'t been charged. '
        'Try another card.',
  PaymentOutcome.review =>
    "We received your payment and we're checking it. "
        "You don't need to pay again.",
  PaymentOutcome.unknown =>
    "We couldn't confirm your payment yet. If you paid, this page "
        'will update on its own.',
};

/// Plain-language line for why a checkout couldn't be started.
String paymentErrorText(PaymentException e) => switch (e.code) {
  'already_paid' => 'This order is already paid.',
  'order_cancelled' => 'This request was cancelled, so it can\'t be paid.',
  'paystack_error' =>
    "The payment provider isn't responding. Try again in a moment.",
  'unauthorized' => 'Please log in again to pay.',
  _ => "We couldn't start the payment. Please try again.",
};
