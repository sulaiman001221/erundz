import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/payment_repository.dart';
import '../models/order_model.dart';
import '../screens/payment_screen.dart';
import 'order_provider.dart';

final paymentRepositoryProvider = Provider<PaymentRepository>(
  (ref) => SupabasePaymentRepository(Supabase.instance.client),
);

/// How the checkout page is shown. Tests replace this with a fake, since a
/// WebView can't run in a widget test.
typedef CheckoutLauncher =
    Future<CheckoutResult> Function(
      BuildContext context,
      PaymentSession session,
    );

final checkoutLauncherProvider = Provider<CheckoutLauncher>(
  (ref) =>
      (context, session) => PaymentScreen.open(context, session),
);

final paymentFlowProvider = Provider<PaymentFlow>(
  (ref) => PaymentFlow(
    ref.watch(paymentRepositoryProvider),
    ref.watch(checkoutLauncherProvider),
  ),
);

/// The whole pay sequence for one order: ask the server for a checkout, show
/// it, then ask the server what really happened.
class PaymentFlow {
  PaymentFlow(this._repo, this._launch);

  final PaymentRepository _repo;
  final CheckoutLauncher _launch;

  /// Throws [PaymentException] only if the checkout can't be started.
  Future<PaymentOutcome> pay(BuildContext context, String orderId) async {
    final session = await _repo.initialize(orderId);
    if (!context.mounted) return PaymentOutcome.unknown;
    await _launch(context, session);
    // Always ask, even after a cancel: the customer may have paid and closed
    // the page before the redirect. The server is the only judge.
    try {
      return await _repo.verify(session.reference);
    } on PaymentException {
      return PaymentOutcome.unknown;
    }
  }
}

/// The order for [requestId], kept live by Realtime (so the webhook marking it
/// paid shows up without any action in the app).
final orderForRequestProvider = Provider.family<OrderModel?, String>((
  ref,
  requestId,
) {
  final orders = ref.watch(ordersProvider).value;
  if (orders == null) return null;
  for (final o in orders) {
    if (o.requestId == requestId) return o;
  }
  return null;
});

/// Orders whose card payment the server is still checking. They must not be
/// paid a second time, so the app hides "Pay" for them.
final checkingPaymentsProvider =
    NotifierProvider<CheckingPaymentsNotifier, Set<String>>(
      CheckingPaymentsNotifier.new,
    );

class CheckingPaymentsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void add(String orderId) => state = {...state, orderId};
}
