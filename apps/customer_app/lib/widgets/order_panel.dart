import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/errand_request.dart';
import '../models/order_model.dart';
import '../models/rider_model.dart';
import '../providers/payment_provider.dart';
import '../utils/app_theme.dart';
import '../utils/money.dart';
import 'avatars.dart';
import 'order_actions.dart';
import 'route_ladder.dart';

/// What the customer is told about an order that is in progress: the headline,
/// the progress, who has it, the trip, the price and what they can do. The
/// home page shows it under the map; the order screen shows it in its sheet.
class OrderPanel extends ConsumerWidget {
  const OrderPanel({
    super.key,
    required this.request,
    required this.order,
    this.assigned,
    this.preferred,
    this.eta,
    this.onDetails,
  });

  final ErrandRequest request;
  final OrderModel order;
  final Rider? assigned;
  final Rider? preferred;

  /// The line under the headline ("Rider is 400 m from pickup...").
  final String? eta;

  /// Opens the order's own screen. Null on that screen.
  final VoidCallback? onDetails;

  /// The headline for where the order is.
  static String headline(OrderModel order, Rider? assigned, Rider? preferred) {
    switch (order.stage) {
      case OrderStage.unpaid:
        return 'Waiting for payment';
      case OrderStage.requested:
      case OrderStage.paid:
        return preferred != null && order.providerId == null
            ? "Asking ${preferred.firstName} first"
            : 'Finding you a rider';
      case OrderStage.accepted:
        return assigned == null
            ? 'Your rider is on the way'
            : '${assigned.firstName} is on the way to pick up';
      case OrderStage.pickedUp:
        return 'Picked up';
      case OrderStage.onTheWay:
        return 'On the way to the drop-off';
      case OrderStage.delivered:
      case OrderStage.completed:
        return 'Delivered';
      case OrderStage.cancelled:
        return 'Cancelled';
      case OrderStage.refundDue:
        return 'Cancelled, refund due';
    }
  }

  /// On a rebooking, says what became of "ask the same rider".
  static String? riderNote(
    ErrandRequest request,
    OrderModel order,
    Rider? assigned,
    Rider? preferred,
  ) {
    if (request.preferredProviderId == null) return null;
    final first = preferred?.firstName ?? 'your last rider';
    if (order.providerId == null) {
      return order.stage.isFinished ? null : "We're asking $first first.";
    }
    if (order.providerId == request.preferredProviderId) {
      return '$first again, as you asked.';
    }
    final other = assigned?.firstName ?? 'another rider';
    return "$first wasn't available, so $other took it.";
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stage = order.stage;
    final finished = stage.isFinished;
    final note = riderNote(request, order, assigned, preferred);
    final reached = stage.flowIndex + 1;
    // A card payment the server is still checking: don't offer to pay again.
    final checking =
        !order.isPaid && ref.watch(checkingPaymentsProvider).contains(order.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    checking
                        ? "We're checking your payment"
                        : headline(order, assigned, preferred),
                    key: const Key('order-headline'),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      height: 1.2,
                    ),
                  ),
                  if (eta != null && !finished) ...[
                    const SizedBox(height: 3),
                    Text(
                      eta!,
                      key: const Key('eta-label'),
                      style: const TextStyle(
                        color: AppColors.grayText,
                        height: 1.3,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              key: const Key('stage-badge'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: stage.color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                stage.label,
                style: TextStyle(
                  color: stage.color,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
        if (note != null) ...[
          const SizedBox(height: 8),
          Text(
            note,
            key: const Key('rider-note'),
            style: const TextStyle(fontWeight: FontWeight.w700, height: 1.3),
          ),
        ],
        if (!finished) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              for (var i = 0; i < 5; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: i < reached ? AppColors.text : AppColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            if (assigned != null)
              RiderAvatar(rider: assigned!, size: 48)
            else
              ServiceThumb(service: request.service, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    assigned?.firstName ?? 'Erundz Bike',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    assigned == null
                        ? request.description
                        : 'Erundz Bike · ${request.description}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.grayText),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatRand(order.customerAmountCents),
                  key: const Key('order-price'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      order.paymentMethod.icon,
                      size: 14,
                      color: AppColors.grayText,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      order.paymentLabel,
                      key: const Key('payment-label'),
                      style: const TextStyle(
                        color: AppColors.grayText,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),
        RouteLadder(
          from: request.pickupAddress,
          to: request.deliveryAddress,
          maxLines: 2,
        ),
        if (order.canPay && !checking) ...[
          const SizedBox(height: 14),
          FilledButton(
            key: const Key('pay-now-button'),
            onPressed: () => payOrder(context, ref, order),
            child: Text('Pay ${formatRand(order.customerAmountCents)}'),
          ),
        ],
        if (finished) ...[
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const Key('rebook-button'),
            onPressed: () => rebook(context, ref, request),
            icon: const Icon(Icons.replay_rounded),
            label: const Text('Rebook'),
          ),
        ],
        if (onDetails != null) ...[
          const SizedBox(height: 10),
          OutlinedButton(
            key: const Key('order-details'),
            onPressed: onDetails,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              foregroundColor: AppColors.text,
              side: const BorderSide(color: AppColors.border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            child: const Text('Order details'),
          ),
        ],
        if (!finished && request.canCancel)
          Center(
            child: TextButton(
              key: const Key('cancel-button'),
              onPressed: () =>
                  cancelRequest(context, ref, request.id, paid: order.isPaid),
              style: TextButton.styleFrom(foregroundColor: AppColors.red),
              child: const Text('Cancel'),
            ),
          ),
      ],
    );
  }
}
