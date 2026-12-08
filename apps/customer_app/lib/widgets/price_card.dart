import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/pricing_repository.dart';
import '../utils/app_theme.dart';
import '../utils/money.dart';

/// The automatic price on the Send and Receive forms.
class PriceCard extends StatelessWidget {
  const PriceCard({
    super.key,
    required this.quote,
    required this.withInstructions,
    required this.onRetry,
  });

  /// Null until both addresses have been picked.
  final AsyncValue<Quote>? quote;
  final bool withInstructions;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final quote = this.quote;
    final Widget child;
    if (quote == null) {
      child = const _Message('Choose both addresses to see your price.');
    } else if (quote.isLoading) {
      child = const Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: Colors.white,
            ),
          ),
          SizedBox(width: 12),
          Expanded(child: _Message('Working out your price...')),
        ],
      );
    } else if (quote.hasError) {
      final error = quote.error;
      final tooFar = error is QuoteException && error.code == 'too_far';
      child = Row(
        children: [
          Expanded(
            child: _Message(
              tooFar
                  ? "That's further than our riders go "
                        '(${error.maxKm ?? 60} km at most).'
                  : "We couldn't price this trip.",
            ),
          ),
          if (!tooFar)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: const Text('Try again'),
            ),
        ],
      );
    } else {
      final value = quote.requireValue;
      final km = (value.distanceM / 1000).toStringAsFixed(1);
      final minutes = (value.durationS / 60).ceil();
      child = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            formatRand(value.total(withInstructions: withInstructions)),
            key: const Key('price-amount'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 36,
              fontWeight: FontWeight.w900,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 4),
          _Message('$km km · about $minutes min'),
          if (withInstructions && value.convenienceCents > 0)
            _Message(
              'Includes ${formatRand(value.convenienceCents)} for your '
              'special instructions.',
            ),
        ],
      );
    }

    return Container(
      key: const Key('price-card'),
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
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
            'YOUR PRICE',
            style: TextStyle(
              color: Colors.white54,
              fontSize: 11,
              letterSpacing: 1.4,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: const TextStyle(color: Colors.white70, height: 1.35));
}
