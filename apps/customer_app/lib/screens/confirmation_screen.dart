import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/order_model.dart';
import '../models/request_model.dart';
import '../providers/service_provider.dart';
import '../utils/app_theme.dart';

class ConfirmationScreen extends ConsumerWidget {
  const ConfirmationScreen({
    super.key,
    required this.order,
    required this.request,
  });

  final OrderModel order;
  final RequestModel request;

  void _backHome(BuildContext context, WidgetRef ref) {
    ref.read(navIndexProvider.notifier).select(0);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _backHome(context, ref);
      },
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Spacer(),
                Container(
                  width: 92,
                  height: 92,
                  decoration: const BoxDecoration(
                    color: AppColors.text,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 56,
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Request sent!',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  '${order.displayId} · ${order.category}',
                  style: const TextStyle(color: AppColors.gray, fontSize: 15),
                ),
                const SizedBox(height: 4),
                const Text(
                  'We\'re finding a rider near you.',
                  style: TextStyle(color: AppColors.gray, fontSize: 15),
                ),
                const SizedBox(height: 28),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      _Row('From', order.from),
                      _Row('To', order.to),
                      _Row('Item', request.description),
                      if (request.hasInstructions)
                        _Row('Instructions', request.instructions),
                      _Row('Budget', 'R${request.budget}', last: true),
                    ],
                  ),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () => _backHome(context, ref),
                  child: const Text('Back to home'),
                ),
              ],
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
