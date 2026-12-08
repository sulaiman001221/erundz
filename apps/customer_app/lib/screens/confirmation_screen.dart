import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/payment_repository.dart';
import '../models/errand_request.dart';
import '../models/order_model.dart';
import '../providers/order_provider.dart';
import '../providers/payment_provider.dart';
import '../providers/service_provider.dart';
import '../utils/app_theme.dart';
import '../utils/money.dart';
import '../utils/payment_text.dart';
import '../widgets/route_map_preview.dart';

/// Shown right after a request is saved. With [payOnOpen] it starts the
/// payment straight away ("Confirm & Pay"); otherwise the customer taps Pay.
/// The payment status is live: when the server marks the order paid (by
/// verification or webhook) this screen updates by itself.
class ConfirmationScreen extends ConsumerStatefulWidget {
  const ConfirmationScreen({
    super.key,
    required this.request,
    required this.order,
    this.payOnOpen = false,
  });

  final ErrandRequest request;
  final OrderModel order;
  final bool payOnOpen;

  @override
  ConsumerState<ConfirmationScreen> createState() => _ConfirmationScreenState();
}

class _ConfirmationScreenState extends ConsumerState<ConfirmationScreen> {
  bool _busy = false;
  PaymentOutcome? _outcome;
  String? _message;

  @override
  void initState() {
    super.initState();
    if (widget.payOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _pay());
    }
  }

  Future<void> _pay() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final outcome = await ref
          .read(paymentFlowProvider)
          .pay(context, widget.order.id);
      if (!mounted) return;
      setState(() {
        _outcome = outcome;
        _message = paymentOutcomeMessage(outcome);
      });
    } on PaymentException catch (e) {
      if (!mounted) return;
      setState(() => _message = paymentErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _leave({required int tab}) {
    ref.read(navIndexProvider.notifier).select(tab);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final order =
        ref.watch(orderForRequestProvider(request.id)) ?? widget.order;
    final paid = order.isPaid || _outcome == PaymentOutcome.paid;
    final checking = !paid && _outcome == PaymentOutcome.review;
    final preferred = ref
        .watch(ridersProvider)
        .value?[request.preferredProviderId]
        ?.firstName;

    final (IconData icon, String title, String subtitle) = paid
        ? (
            Icons.check_rounded,
            'Payment received',
            preferred == null
                ? "We're finding a rider near you."
                : "We're asking $preferred first.",
          )
        : checking
        ? (
            Icons.hourglass_top_rounded,
            "We're checking your payment",
            'Hang tight, this only takes a moment.',
          )
        : order.isCancelled
        ? (Icons.close_rounded, 'Request cancelled', 'Nothing was charged.')
        : (
            Icons.receipt_long_outlined,
            'Request saved',
            'Pay to get a rider on it.',
          );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) _leave(tab: 0);
      },
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight:
                    MediaQuery.sizeOf(context).height -
                    MediaQuery.paddingOf(context).vertical -
                    48,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      color: paid ? AppColors.text : AppColors.surfaceHigh,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      color: paid ? Colors.white : AppColors.text,
                      size: 52,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${request.displayId} · ${request.categoryLabel}',
                    style: const TextStyle(color: AppColors.gray, fontSize: 15),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(color: AppColors.gray, fontSize: 15),
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      _message!,
                      key: const Key('payment-message'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(height: 1.35),
                    ),
                  ],
                  const SizedBox(height: 24),
                  RouteMapPreview(request: request),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        _Row('From', request.pickupAddress),
                        _Row('To', request.deliveryAddress),
                        _Row('Item', request.description),
                        if (request.hasInstructions)
                          _Row('Instructions', request.specialInstructions!),
                        _Row(
                          'Total',
                          formatRand(order.customerAmountCents),
                          last: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  if (!paid && order.canPay && !checking)
                    FilledButton(
                      onPressed: _busy ? null : _pay,
                      child: _busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'Pay ${formatRand(order.customerAmountCents)}',
                            ),
                    )
                  else
                    FilledButton(
                      onPressed: () => _leave(tab: 1),
                      child: const Text('View in Activity'),
                    ),
                  const SizedBox(height: 12),
                  if (!paid && order.canPay && !checking)
                    OutlinedButton(
                      onPressed: _busy ? null : () => _leave(tab: 1),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        foregroundColor: AppColors.text,
                        side: const BorderSide(color: AppColors.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      child: const Text('View in Activity'),
                    ),
                  TextButton(
                    onPressed: _busy ? null : () => _leave(tab: 0),
                    child: const Text('Back to home'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.last = false});

  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(label, style: const TextStyle(color: AppColors.gray)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
