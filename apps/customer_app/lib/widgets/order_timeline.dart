import 'package:flutter/material.dart';

import '../models/order_model.dart';
import '../models/tracking_models.dart';
import '../utils/app_theme.dart';

/// The order's progress, one row per step, filled in as `order_events` arrive.
class OrderTimeline extends StatelessWidget {
  const OrderTimeline({super.key, required this.order, required this.events});

  final OrderModel order;
  final List<OrderEvent> events;

  OrderEvent? _eventFor(String status) {
    for (final e in events) {
      if (e.status == status) return e;
    }
    return null;
  }

  static String _time(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final stage = order.stage;
    final reachedIndex = stage.flowIndex;
    final steps = OrderStage.flow;

    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          _Step(
            key: Key('timeline-${steps[i].eventStatus}'),
            label: steps[i].label,
            time: _eventFor(steps[i].eventStatus!)?.createdAt,
            done: _eventFor(steps[i].eventStatus!) != null || i <= reachedIndex,
            current: i == reachedIndex,
            waiting: stage == OrderStage.unpaid && i == 0,
            last: i == steps.length - 1 && !order.isCancelled,
          ),
        if (order.isCancelled)
          _Step(
            key: const Key('timeline-cancelled'),
            label: stage == OrderStage.refundDue
                ? 'Cancelled, refund due'
                : 'Cancelled',
            time: _eventFor('cancelled')?.createdAt,
            done: true,
            current: true,
            danger: true,
            last: true,
          ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    super.key,
    required this.label,
    required this.done,
    required this.current,
    required this.last,
    this.time,
    this.waiting = false,
    this.danger = false,
  });

  final String label;
  final DateTime? time;
  final bool done;
  final bool current;
  final bool last;
  final bool waiting;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger
        ? AppColors.red
        : done
        ? AppColors.text
        : AppColors.gray;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Icon(
                  danger
                      ? Icons.cancel
                      : done
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  size: 22,
                  color: color,
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: done && !current
                          ? AppColors.text
                          : AppColors.border,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      waiting ? '$label (waiting for payment)' : label,
                      style: TextStyle(
                        color: color,
                        fontWeight: current ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                  ),
                  if (time != null)
                    Text(
                      OrderTimeline._time(time!),
                      style: const TextStyle(
                        color: AppColors.gray,
                        fontSize: 13,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
