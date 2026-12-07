import 'package:flutter/material.dart';

import '../models/errand_request.dart';
import '../models/order_model.dart';
import '../utils/app_theme.dart';
import '../utils/money.dart';

/// One request in the Activity list, with its payment status. Placeholder
/// styling until the Activity design lands.
class RequestTile extends StatelessWidget {
  const RequestTile({
    super.key,
    required this.request,
    this.order,
    this.onCancel,
    this.onPay,
    this.onTap,
  });

  final ErrandRequest request;

  /// The order created with the request; carries the payment status.
  final OrderModel? order;
  final VoidCallback? onCancel;
  final VoidCallback? onPay;

  /// Opens the live order screen.
  final VoidCallback? onTap;

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String get _when {
    final d = request.createdAt;
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '${d.day} ${_months[d.month - 1]}, $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final status = request.status;
    final order = this.order;
    return Material(
      color: AppColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      request.categoryLabel,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    formatRand(
                      order?.customerAmountCents ?? request.budgetCents,
                    ),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '${request.displayId} · $_when',
                style: const TextStyle(color: AppColors.gray, fontSize: 12),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.trip_origin,
                    size: 14,
                    color: AppColors.text,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      request.pickupAddress,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.grayText),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      size: 16,
                      color: AppColors.gray,
                    ),
                  ),
                  Flexible(
                    child: Text(
                      request.deliveryAddress,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.grayText),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                request.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // One live badge: where the order is, from payment to delivery.
                  if (order != null)
                    _Chip(
                      key: const Key('stage-chip'),
                      label: order.stage.label,
                      color: order.stage.color,
                    )
                  else
                    _Chip(label: status.label, color: status.color),
                  if (onPay != null && order != null && order.canPay)
                    TextButton(
                      key: const Key('pay-now-button'),
                      onPressed: onPay,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.text,
                        textStyle: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      child: Text(
                        'Pay ${formatRand(order.customerAmountCents)}',
                      ),
                    ),
                  if (onCancel != null && request.canCancel)
                    TextButton(
                      key: const Key('cancel-button'),
                      onPressed: onCancel,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.red,
                      ),
                      child: const Text('Cancel'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
