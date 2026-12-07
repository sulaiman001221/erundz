import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/payment_repository.dart';
import '../models/order_model.dart';
import '../providers/order_provider.dart';
import '../providers/payment_provider.dart';
import '../providers/request_provider.dart';
import '../providers/tracking_provider.dart';
import '../utils/app_theme.dart';
import '../utils/payment_text.dart';
import '../widgets/reconnecting_banner.dart';
import '../widgets/request_tile.dart';
import 'order_detail_screen.dart';

/// The customer's requests, live from Supabase. Styling is a placeholder until
/// the Activity design arrives.
class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key});

  Future<void> _pay(
    BuildContext context,
    WidgetRef ref,
    OrderModel order,
  ) async {
    String? message;
    try {
      final outcome = await ref
          .read(paymentFlowProvider)
          .pay(context, order.id);
      message = paymentOutcomeMessage(outcome);
    } on PaymentException catch (e) {
      message = paymentErrorText(e);
    }
    if (message == null || !context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _cancel(
    BuildContext context,
    WidgetRef ref,
    String id, {
    required bool paid,
  }) async {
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
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(requestActionsProvider).cancel(id);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('That request can no longer be cancelled.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(requestsProvider);
    final orders = ref.watch(ordersProvider);
    final ordersByRequest = {
      for (final o in orders.value ?? const <OrderModel>[]) o.requestId: o,
    };
    final reconnecting =
        !(ref.watch(reachabilityProvider).value ?? true) ||
        requests.hasError ||
        orders.hasError;

    return SafeArea(
      bottom: false,
      child: requests.when(
        // Keep showing the list while it refreshes or reconnects.
        skipLoadingOnReload: true,
        skipError: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('We couldn\'t load your activity.'),
              TextButton(
                onPressed: () => ref.invalidate(requestsProvider),
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
        data: (items) {
          if (items.isEmpty) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.receipt_long_outlined,
                    size: 56,
                    color: AppColors.gray,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'No activity yet',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Your requests will show up here.',
                    style: TextStyle(color: AppColors.gray),
                  ),
                ],
              ),
            );
          }
          return ListView.separated(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              40 + MediaQuery.paddingOf(context).bottom,
            ),
            itemCount: items.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              if (i == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(bottom: 4),
                      child: Text(
                        'Activity',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (reconnecting) ...[
                      const SizedBox(height: 8),
                      const ReconnectingBanner(),
                    ],
                  ],
                );
              }
              final r = items[i - 1];
              final order = ordersByRequest[r.id];
              return RequestTile(
                request: r,
                order: order,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => OrderDetailScreen(requestId: r.id),
                  ),
                ),
                onPay: order != null && order.canPay
                    ? () => _pay(context, ref, order)
                    : null,
                onCancel: r.canCancel
                    ? () => _cancel(
                        context,
                        ref,
                        r.id,
                        paid: order?.isPaid ?? false,
                      )
                    : null,
              );
            },
          );
        },
      ),
    );
  }
}
