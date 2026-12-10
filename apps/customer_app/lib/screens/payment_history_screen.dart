import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/errand_request.dart';
import '../models/order_model.dart';
import '../providers/order_provider.dart';
import '../providers/profile_stats_provider.dart';
import '../providers/request_provider.dart';
import '../utils/app_theme.dart';
import '../utils/dates.dart';
import '../utils/money.dart';
import '../widgets/sub_page.dart';
import 'order_detail_screen.dart';

/// Every order money has moved on: paid, owed back or refunded.
class PaymentHistoryScreen extends ConsumerWidget {
  const PaymentHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = {
      for (final r
          in ref.watch(requestsProvider).value ?? const <ErrandRequest>[])
        r.id: r,
    };
    final paid = [
      for (final o in ref.watch(ordersProvider).value ?? const <OrderModel>[])
        if (o.paymentStatus != PaymentStatus.pending &&
            requests.containsKey(o.requestId))
          o,
    ];
    final total = ref.watch(profileStatsProvider).paidCents;

    return SubPage(
      title: 'Payments',
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.cardTop, AppColors.cardBottom],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'PAID TO DATE',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 11,
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                formatRand(total),
                key: const Key('paid-total'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 36,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const Text(
                'You pay on Paystack\'s secure page. Erundz never sees or '
                'stores your card. Cash is paid to your rider.',
                style: TextStyle(color: Colors.white70, height: 1.35),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (paid.isEmpty)
          const Text(
            'Your payments will be listed here.',
            style: TextStyle(color: AppColors.grayText),
          )
        else
          RowGroup(
            rows: [
              for (final o in paid)
                GroupRow(
                  key: Key('payment-${o.requestId}'),
                  icon: o.isPaid
                      ? Icons.check_circle_outline_rounded
                      : Icons.undo_rounded,
                  title: ErrandRequest.placeName(
                    requests[o.requestId]!.deliveryAddress,
                  ),
                  subtitle:
                      '${dayAndTime(requests[o.requestId]!.createdAt)} · '
                      '${o.paymentLabel}',
                  trailing: Text(
                    formatRand(o.customerAmountCents),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => OrderDetailScreen(requestId: o.requestId),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
