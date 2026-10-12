import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/errand_request.dart';
import '../providers/service_provider.dart';
import '../utils/app_theme.dart';

class ConfirmationScreen extends ConsumerWidget {
  const ConfirmationScreen({super.key, required this.request});

  final ErrandRequest request;

  void _leave(BuildContext context, WidgetRef ref, {required int tab}) {
    ref.read(navIndexProvider.notifier).select(tab);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave(context, ref, tab: 0);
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
                    '${request.displayId} · ${request.categoryLabel}',
                    style: const TextStyle(color: AppColors.gray, fontSize: 15),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    "We're finding a rider near you.",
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
                        _Row('From', request.pickupAddress),
                        _Row('To', request.deliveryAddress),
                        _Row('Item', request.description),
                        if (request.hasInstructions)
                          _Row('Instructions', request.specialInstructions!),
                        _Row('Budget', request.budgetLabel, last: true),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  // Paystack arrives in Stage 3; the button exists but is off.
                  FilledButton(
                    onPressed: null,
                    child: Text('Pay ${request.budgetLabel}'),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Card payments are coming soon.',
                    style: TextStyle(color: AppColors.gray, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => _leave(context, ref, tab: 1),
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
                    onPressed: () => _leave(context, ref, tab: 0),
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
