import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/pricing_repository.dart';
import '../data/request_repository.dart';
import '../models/errand_request.dart';
import '../models/payment_method.dart';
import '../models/request_model.dart';
import '../providers/pricing_provider.dart';
import '../providers/request_provider.dart';
import '../providers/ride_provider.dart';
import '../utils/app_theme.dart';
import '../utils/constants.dart';
import '../utils/money.dart';
import 'avatars.dart';

/// The second step of asking for a ride: the trip is on the map above, and
/// this sheet shows what is on offer and what it costs, what is being moved,
/// and how it will be paid. One tap asks for it.
class RideOptions extends ConsumerStatefulWidget {
  const RideOptions({super.key, required this.onPlaced});

  /// Called once the request is saved, so the home page can take over (and
  /// open the card payment).
  final Future<void> Function(PlacedRequest placed) onPlaced;

  @override
  ConsumerState<RideOptions> createState() => _RideOptionsState();
}

class _RideOptionsState extends ConsumerState<RideOptions> {
  late final _description = TextEditingController(
    text: ref.read(rideProvider).description,
  );
  late final _instructions = TextEditingController(
    text: ref.read(rideProvider).instructions,
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _description.dispose();
    _instructions.dispose();
    super.dispose();
  }

  Future<void> _request(Quote quote) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final placed = await ref
          .read(requestActionsProvider)
          .submit(ref.read(rideProvider).toRequest(quote));
      if (!mounted) return;
      await widget.onPlaced(placed);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = "We couldn't send your request. Please try again.";
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ride = ref.watch(rideProvider);
    final notifier = ref.read(rideProvider.notifier);
    final trip = ride.trip;
    final quote = trip == null ? null : ref.watch(quoteProvider(trip));
    final value = quote?.value;
    final total = value?.total(withInstructions: ride.hasInstructions);
    final inset = MediaQuery.paddingOf(context);

    return Material(
      key: const Key('ride-options'),
      color: AppColors.surface,
      elevation: 12,
      shadowColor: Colors.black,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(20, 10, 20, 16 + inset.bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 5,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _TripRow(
                from: ErrandRequest.placeName(ride.pickup!.address),
                to: ErrandRequest.placeName(ride.delivery!.address),
                onTap: notifier.editRoute,
              ),
              const SizedBox(height: 14),
              _Vehicle(
                service: ride.service,
                quote: quote,
                total: total,
                withInstructions: ride.hasInstructions,
                onRetry: () => ref.invalidate(quoteProvider(trip!)),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('ride-description'),
                controller: _description,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                onChanged: notifier.setDescription,
                decoration: const InputDecoration(
                  labelText: 'What are we moving?',
                  prefixIcon: Icon(
                    Icons.inventory_2_outlined,
                    color: AppColors.text,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final item in AppConstants.itemDescriptions)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(
                          label: Text(item),
                          backgroundColor: AppColors.background,
                          side: BorderSide.none,
                          shape: const StadiumBorder(),
                          labelStyle: const TextStyle(
                            color: AppColors.text,
                            fontWeight: FontWeight.w600,
                          ),
                          onPressed: () {
                            _description.text = item;
                            notifier.setDescription(item);
                          },
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('ride-instructions'),
                controller: _instructions,
                textCapitalization: TextCapitalization.sentences,
                onChanged: notifier.setInstructions,
                decoration: const InputDecoration(
                  labelText: 'Special instructions (optional)',
                  prefixIcon: Icon(
                    Icons.edit_note_rounded,
                    color: AppColors.text,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  for (final m in PaymentMethod.values) ...[
                    if (m != PaymentMethod.values.first)
                      const SizedBox(width: 10),
                    Expanded(
                      child: _MethodTile(
                        method: m,
                        selected: ride.method == m,
                        onTap: () => notifier.setMethod(m),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(
                  ride.method.hint,
                  key: const Key('method-hint'),
                  style: const TextStyle(
                    color: AppColors.grayText,
                    fontSize: 13,
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  key: const Key('ride-error'),
                  style: const TextStyle(color: AppColors.red),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton(
                key: const Key('ride-request'),
                onPressed: _busy || !ride.ready || value == null
                    ? null
                    : () => _request(value),
                child: _busy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        total == null
                            ? 'Request Erundz Bike'
                            : 'Request Erundz Bike · ${formatRand(total)}',
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Sandton City to Cosmo City": tap to change either.
class _TripRow extends StatelessWidget {
  const _TripRow({required this.from, required this.to, required this.onTap});

  final String from;
  final String to;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: const Key('trip-row'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                from,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Icon(Icons.arrow_forward_rounded, size: 18),
            ),
            Expanded(
              child: Text(
                to,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'Edit',
              style: TextStyle(
                color: AppColors.grayText,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The one vehicle on offer, in the style of a ride option: picture, name,
/// how far and how long, and the price on the right.
class _Vehicle extends StatelessWidget {
  const _Vehicle({
    required this.service,
    required this.quote,
    required this.total,
    required this.withInstructions,
    required this.onRetry,
  });

  final ServiceType service;
  final AsyncValue<Quote>? quote;
  final int? total;
  final bool withInstructions;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final q = quote;
    final Widget detail;
    if (q == null || q.isLoading) {
      detail = const Text(
        'Working out your price...',
        style: TextStyle(color: AppColors.grayText),
      );
    } else if (q.hasError) {
      detail = const Text(
        "We couldn't price this trip.",
        style: TextStyle(color: AppColors.red),
      );
    } else {
      final v = q.requireValue;
      final km = (v.distanceM / 1000).toStringAsFixed(1);
      final minutes = (v.durationS / 60).ceil();
      detail = Text(
        withInstructions && v.convenienceCents > 0
            ? '$km km · about $minutes min · incl. instructions'
            : '$km km · about $minutes min',
        style: const TextStyle(color: AppColors.grayText),
      );
    }

    return Container(
      key: const Key('vehicle-option'),
      padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.text, width: 2),
      ),
      child: Row(
        children: [
          ServiceThumb(service: service, size: 62),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Erundz Bike',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 2),
                detail,
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (q != null && q.hasError)
            TextButton(onPressed: onRetry, child: const Text('Try again'))
          else if (total != null)
            Text(
              formatRand(total!),
              key: const Key('price-amount'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            )
          else
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
        ],
      ),
    );
  }
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({
    required this.method,
    required this.selected,
    required this.onTap,
  });

  final PaymentMethod method;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Pay by ${method.label}',
      child: InkWell(
        key: Key('method-${method.dbValue}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
          decoration: BoxDecoration(
            color: selected ? AppColors.text : AppColors.background,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Icon(
                method.icon,
                size: 22,
                color: selected ? Colors.white : AppColors.text,
              ),
              const SizedBox(width: 10),
              Text(
                method.label,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: selected ? Colors.white : AppColors.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
