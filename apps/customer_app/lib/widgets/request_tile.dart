import 'package:flutter/material.dart';

import '../models/errand_request.dart';
import '../utils/app_theme.dart';

/// One request in the Activity list. Placeholder styling until the Activity
/// design lands.
class RequestTile extends StatelessWidget {
  const RequestTile({
    super.key,
    required this.request,
    this.onCancel,
    this.paid = false,
  });

  final ErrandRequest request;
  final VoidCallback? onCancel;
  final bool paid;

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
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
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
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
                request.budgetLabel,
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
              const Icon(Icons.trip_origin, size: 14, color: AppColors.text),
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
          Row(
            children: [
              _Chip(label: status.label, color: status.color),
              if (paid) ...[
                const SizedBox(width: 8),
                const _Chip(label: 'Paid', color: AppColors.green),
              ],
              const Spacer(),
              if (onCancel != null && request.canCancel)
                TextButton(
                  onPressed: onCancel,
                  style: TextButton.styleFrom(foregroundColor: AppColors.red),
                  child: const Text('Cancel'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.color});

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
