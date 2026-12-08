import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/payment_repository.dart';
import '../data/request_repository.dart';
import '../models/errand_request.dart';
import '../models/order_model.dart';
import '../providers/order_provider.dart';
import '../providers/payment_provider.dart';
import '../providers/pricing_provider.dart';
import '../providers/request_provider.dart';
import '../screens/confirmation_screen.dart';
import '../utils/app_theme.dart';
import '../utils/money.dart';
import '../utils/payment_text.dart';
import 'avatars.dart';
import 'route_ladder.dart';

/// Pay, cancel and rebook, shared by the Activity list and the order screen.
Future<void> payOrder(
  BuildContext context,
  WidgetRef ref,
  OrderModel order,
) async {
  final messenger = ScaffoldMessenger.of(context);
  String? message;
  try {
    final outcome = await ref.read(paymentFlowProvider).pay(context, order.id);
    message = paymentOutcomeMessage(outcome);
  } on PaymentException catch (e) {
    message = paymentErrorText(e);
  }
  if (message != null) {
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }
}

Future<void> cancelRequest(
  BuildContext context,
  WidgetRef ref,
  String requestId, {
  required bool paid,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final actions = ref.read(requestActionsProvider);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Cancel this request?'),
      content: Text(
        paid
            ? "You've already paid for this request. Cancelling flags "
                  'your payment for a refund.'
            : 'You can only cancel before a rider accepts it.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Keep it'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Cancel request'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  try {
    await actions.cancel(requestId);
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text('That request can no longer be cancelled.')),
    );
  }
}

/// Shows what will be rebooked; on confirm saves it and goes to payment.
Future<void> rebook(BuildContext context, ErrandRequest request) async {
  final placed = await showModalBottomSheet<PlacedRequest>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    builder: (_) => _RebookSheet(request: request),
  );
  if (placed == null || !context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ConfirmationScreen(
        request: placed.request,
        order: placed.order,
        payOnOpen: true,
      ),
    ),
  );
}

class _RebookSheet extends ConsumerStatefulWidget {
  const _RebookSheet({required this.request});

  final ErrandRequest request;

  @override
  ConsumerState<_RebookSheet> createState() => _RebookSheetState();
}

class _RebookSheetState extends ConsumerState<_RebookSheet> {
  bool _busy = false;
  bool _failed = false;

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final placed = await ref
          .read(requestActionsProvider)
          .rebook(widget.request.id);
      if (mounted) Navigator.of(context).pop(placed);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final order = ref.watch(orderForRequestProvider(request.id));
    final rider = ref
        .watch(ridersProvider)
        .value?[order?.providerId ?? request.preferredProviderId];
    // Rebooking is charged at today's price, which the server works out.
    final today = ref.watch(rebookPriceProvider(request.id));
    final cents = today.value;
    final price = cents == null ? null : formatRand(cents);
    final before = order?.customerAmountCents ?? request.budgetCents;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        22,
        0,
        22,
        20 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Same again?',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(
            '${request.service.label} · ${request.description}',
            style: const TextStyle(color: AppColors.grayText),
          ),
          if (cents != null && cents != before) ...[
            const SizedBox(height: 4),
            Text(
              "Today's price is $price (last time ${formatRand(before)}).",
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
          const SizedBox(height: 18),
          RouteLadder(
            from: request.pickupAddress,
            to: request.deliveryAddress,
            maxLines: 2,
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                if (rider != null)
                  RiderAvatar(rider: rider, size: 48)
                else
                  ServiceThumb(service: request.service, size: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    rider == null
                        ? "We'll find you a rider."
                        : "We'll ask ${rider.firstName} first. If "
                              "${rider.firstName} can't make it, another "
                              'rider takes it.',
                    key: const Key('rebook-rider'),
                    style: const TextStyle(height: 1.35),
                  ),
                ),
              ],
            ),
          ),
          if (today.hasError) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(child: Text("We couldn't get today's price.")),
                TextButton(
                  onPressed: () =>
                      ref.invalidate(rebookPriceProvider(request.id)),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ],
          if (_failed) ...[
            const SizedBox(height: 12),
            const Text(
              "We couldn't rebook that. Please try again.",
              style: TextStyle(color: AppColors.red),
            ),
          ],
          const SizedBox(height: 18),
          FilledButton(
            key: const Key('rebook-confirm'),
            onPressed: _busy || price == null ? null : _confirm,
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
                    price == null ? 'Confirm & Pay' : 'Confirm & Pay $price',
                  ),
          ),
        ],
      ),
    );
  }
}
