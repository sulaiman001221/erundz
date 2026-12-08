import 'package:flutter/material.dart';

import '../models/errand_request.dart';
import '../models/order_model.dart';
import '../models/rider_model.dart';
import '../utils/app_theme.dart';
import '../utils/dates.dart';
import '../utils/money.dart';
import 'avatars.dart';
import 'route_ladder.dart';

/// An errand that is still going: a dark card with its progress.
class LiveErrandCard extends StatelessWidget {
  const LiveErrandCard({
    super.key,
    required this.request,
    required this.order,
    required this.onOpen,
    this.rider,
    this.preferred,
    this.onPay,
    this.onCancel,
  });

  final ErrandRequest request;
  final OrderModel? order;

  /// Who has it, and who was asked first on a rebooking.
  final Rider? rider;
  final Rider? preferred;
  final VoidCallback onOpen;
  final VoidCallback? onPay;
  final VoidCallback? onCancel;

  /// Paid, accepted, picked up, on the way, delivered.
  static const _steps = 5;

  String get _line {
    final stage = order?.stage;
    if (stage == null || stage == OrderStage.unpaid) {
      return 'Waiting for payment';
    }
    if (rider != null) return '${rider!.firstName} is on it';
    if (preferred != null) return 'Asking ${preferred!.firstName} first';
    return 'Finding you a rider';
  }

  @override
  Widget build(BuildContext context) {
    final order = this.order;
    final stage = order?.stage;
    final reached = (stage?.flowIndex ?? -1) + 1;
    final onPay = this.onPay;
    final tracking = stage?.riderActive ?? false;

    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.cardTop, AppColors.cardBottom],
          ),
          borderRadius: BorderRadius.circular(28),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _StagePill(
                      label: stage?.label ?? request.status.label,
                      color: stage?.color ?? request.status.color,
                    ),
                    const Spacer(),
                    Text(
                      formatRand(
                        order?.customerAmountCents ?? request.budgetCents,
                      ),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            request.service.label.toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 11,
                              letterSpacing: 1.4,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            request.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Image.asset(
                      request.service.asset,
                      width: 84,
                      height: 76,
                      fit: BoxFit.contain,
                      cacheWidth: 260,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                RouteLadder(
                  from: ErrandRequest.placeName(request.pickupAddress),
                  to: ErrandRequest.placeName(request.deliveryAddress),
                  onDark: true,
                  maxLines: 1,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    for (var i = 0; i < _steps; i++) ...[
                      if (i > 0) const SizedBox(width: 5),
                      Expanded(
                        child: Container(
                          height: 4,
                          decoration: BoxDecoration(
                            color: i < reached ? Colors.white : Colors.white24,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Text(_line, style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        key: onPay != null
                            ? const Key('pay-now-button')
                            : const Key('open-order-button'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppColors.onLight,
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed: onPay ?? onOpen,
                        child: Text(
                          onPay != null
                              ? 'Pay ${formatRand(order!.customerAmountCents)}'
                              : (tracking ? 'Track live' : 'View order'),
                        ),
                      ),
                    ),
                    if (onCancel != null) ...[
                      const SizedBox(width: 8),
                      TextButton(
                        key: const Key('cancel-button'),
                        onPressed: onCancel,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white70,
                          minimumSize: const Size(72, 48),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StagePill extends StatelessWidget {
  const _StagePill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('stage-chip'),
      padding: const EdgeInsets.fromLTRB(10, 5, 12, 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.onLight,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// A finished errand, hung on a dotted road by its date.
class PastErrandRow extends StatelessWidget {
  const PastErrandRow({
    super.key,
    required this.request,
    required this.order,
    required this.onOpen,
    required this.onRebook,
    required this.last,
    this.rider,
  });

  final ErrandRequest request;
  final OrderModel? order;
  final Rider? rider;
  final VoidCallback onOpen;
  final VoidCallback onRebook;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final date = request.createdAt;
    final stage = order?.stage;
    // Completed is the normal ending; only say something when it wasn't.
    final note = stage == OrderStage.completed
        ? null
        : (stage?.label ??
              (request.status == RequestStatus.completed
                  ? null
                  : request.status.label));

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 52,
            child: Column(
              children: [
                Container(
                  width: 52,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Text(
                        monthShort(date),
                        style: const TextStyle(
                          color: AppColors.grayText,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${date.day}',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!last)
                  const Expanded(
                    child: CustomPaint(
                      size: Size(2, double.infinity),
                      painter: DottedLine(AppColors.gray),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Material(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(24),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onOpen,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ServiceThumb(service: request.service),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${request.service.label} · '
                                    '${clockTime(date)}',
                                    style: const TextStyle(
                                      color: AppColors.grayText,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    ErrandRequest.placeName(
                                      request.deliveryAddress,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                      height: 1.25,
                                    ),
                                  ),
                                  Text(
                                    [
                                      formatRand(
                                        order?.customerAmountCents ??
                                            request.budgetCents,
                                      ),
                                      ?rider?.firstName,
                                    ].join(' · '),
                                    style: const TextStyle(
                                      color: AppColors.grayText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            FilledButton.icon(
                              key: Key('rebook-${request.id}'),
                              onPressed: onRebook,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.background,
                                foregroundColor: AppColors.text,
                                minimumSize: const Size(0, 40),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                shape: const StadiumBorder(),
                              ),
                              icon: const Icon(Icons.replay_rounded, size: 18),
                              label: const Text('Rebook'),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                note ?? '',
                                maxLines: 2,
                                textAlign: TextAlign.end,
                                style: TextStyle(
                                  color: stage?.color ?? request.status.color,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
