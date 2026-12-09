import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/errand_request.dart';
import '../models/order_model.dart';
import '../models/rider_model.dart';
import '../providers/order_provider.dart';
import '../providers/request_provider.dart';
import '../providers/service_provider.dart';
import '../providers/tracking_provider.dart';
import '../utils/app_theme.dart';
import '../widgets/activity_cards.dart';
import '../widgets/order_actions.dart';
import '../widgets/reconnecting_banner.dart';
import 'order_detail_screen.dart';

/// The customer's errands, live: what is happening now, then the past by date.
class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  /// A `requests.request_type`, or null for everything.
  String? _filter;

  static const _filters = [
    (null, 'All'),
    ('send', 'Send'),
    ('receive', 'Receive'),
  ];

  void _open(ErrandRequest r) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => OrderDetailScreen(requestId: r.id)),
  );

  void _goHome() => ref.read(navIndexProvider.notifier).select(0);

  @override
  Widget build(BuildContext context) {
    final requests = ref.watch(requestsProvider);
    final orders = ref.watch(ordersProvider);
    final riders = ref.watch(ridersProvider).value ?? const <String, Rider>{};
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
        data: (all) {
          final items = [
            for (final r in all)
              if (_filter == null || r.requestType == _filter) r,
          ];
          bool finished(ErrandRequest r) =>
              ordersByRequest[r.id]?.stage.isFinished ??
              (r.status == RequestStatus.completed ||
                  r.status == RequestStatus.cancelled);
          final live = [
            for (final r in items)
              if (!finished(r)) r,
          ];
          final past = [
            for (final r in items)
              if (finished(r)) r,
          ];

          return ListView(
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              24 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              const Text(
                'Activity',
                style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900),
              ),
              if (reconnecting) ...[
                const SizedBox(height: 8),
                const ReconnectingBanner(),
              ],
              if (all.isEmpty)
                _Empty(
                  title: 'No activity yet',
                  text: 'Your errands will show up here.',
                  action: 'Get something done',
                  onTap: _goHome,
                )
              else ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final (value, label) in _filters)
                      _FilterPill(
                        key: Key('filter-${value ?? 'all'}'),
                        label: label,
                        selected: _filter == value,
                        onTap: () => setState(() => _filter = value),
                      ),
                  ],
                ),
                const _Heading('Happening now'),
                if (live.isEmpty)
                  _Empty(
                    title: 'Nothing on the go',
                    text: 'Need something moved?',
                    action: 'Start an errand',
                    onTap: _goHome,
                  )
                else
                  for (final r in live)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _liveCard(r, ordersByRequest[r.id], riders),
                    ),
                const _Heading('Past'),
                if (past.isEmpty)
                  const Text(
                    'Finished errands will collect here.',
                    style: TextStyle(color: AppColors.grayText),
                  )
                else
                  for (var i = 0; i < past.length; i++)
                    PastErrandRow(
                      key: Key('past-${past[i].id}'),
                      request: past[i],
                      order: ordersByRequest[past[i].id],
                      rider: riders[ordersByRequest[past[i].id]?.providerId],
                      last: i == past.length - 1,
                      onOpen: () => _open(past[i]),
                      onRebook: () => rebook(context, ref, past[i]),
                    ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _liveCard(
    ErrandRequest r,
    OrderModel? order,
    Map<String, Rider> riders,
  ) => LiveErrandCard(
    key: Key('live-${r.id}'),
    request: r,
    order: order,
    rider: riders[order?.providerId],
    preferred: riders[r.preferredProviderId],
    onOpen: () => _open(r),
    onPay: order != null && order.canPay
        ? () => payOrder(context, ref, order)
        : null,
    onCancel: r.canCancel
        ? () => cancelRequest(context, ref, r.id, paid: order?.isPaid ?? false)
        : null,
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 12),
    child: Text(
      text,
      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
    ),
  );
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.text : AppColors.surface,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : AppColors.text,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({
    required this.title,
    required this.text,
    required this.action,
    required this.onTap,
  });

  final String title;
  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Image.asset(
                  'assets/send_white_avatar.png',
                  width: 76,
                  height: 76,
                  cacheWidth: 260,
                  color: AppColors.surfaceHigh,
                  colorBlendMode: BlendMode.multiply,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        text,
                        style: const TextStyle(color: AppColors.grayText),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$action →',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
