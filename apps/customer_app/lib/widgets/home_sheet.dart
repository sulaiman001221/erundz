import 'package:flutter/material.dart';

import '../models/promotion_model.dart';
import '../models/request_model.dart';
import '../utils/app_theme.dart';
import 'service_card.dart';

/// The three heights the home sheet rests at, as fractions of the screen.
///
/// - [low]: one row of services that scrolls sideways, most of the map showing
/// - [mid]: all four services with a strip of map above (where it starts)
/// - [full]: covers the map
class SheetLevels {
  const SheetLevels({required this.low, required this.mid});

  final double low;
  final double mid;
  static const full = 1.0;

  /// -1 at [low], 0 at [mid], 1 at [full]; in between while dragging.
  double position(double extent) => extent >= mid
      ? ((extent - mid) / (full - mid)).clamp(0.0, 1.0)
      : -((mid - extent) / (mid - low)).clamp(0.0, 1.0);
}

/// The services panel on the home page. Drag it, or tap its handle.
class HomeSheet extends StatelessWidget {
  const HomeSheet({
    super.key,
    required this.scrollController,
    required this.levels,
    required this.extent,
    required this.services,
    required this.promotion,
    required this.onOpen,
    required this.cardHeight,
    required this.onHandleTap,
    required this.search,
  });

  final ScrollController scrollController;
  final SheetLevels levels;

  /// How tall the sheet is right now (fraction of the screen).
  final double extent;
  final List<ServiceType> services;
  final Promotion? promotion;
  final ValueChanged<ServiceType> onOpen;
  final VoidCallback onHandleTap;
  final double cardHeight;

  /// The search bar, shown inside the sheet once it covers the map.
  final Widget search;

  static const side = 20.0;

  /// Space between the cards and the floating nav.
  static const gapAboveNav = 28.0;

  @override
  Widget build(BuildContext context) {
    final position = levels.position(extent);
    final fullness = position.clamp(0.0, 1.0);
    final compact = position < -0.5;
    final inset = MediaQuery.paddingOf(context);

    final corners = BorderRadius.vertical(
      top: Radius.circular(30 * (1 - fullness)),
    );

    return DecoratedBox(
      key: const Key('service-panel'),
      // A strong shadow upwards, so the panel stands off the map.
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.24),
            blurRadius: 28,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Material(
        // The nav's colour, so everything from here down is one surface.
        color: AppColors.surface,
        borderRadius: corners,
        clipBehavior: Clip.antiAlias,
        child: ListView(
          controller: scrollController,
          physics: const ClampingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: EdgeInsets.only(
            top: inset.top * fullness, // stay under the status bar when full
            bottom: inset.bottom + gapAboveNav,
          ),
          children: [
            SheetHandle(position: position, onTap: onHandleTap),
            if (fullness > 0.6)
              Padding(
                padding: const EdgeInsets.fromLTRB(side, 4, side, 16),
                child: search,
              ),
            if (promotion != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(side, 0, side, 14),
                child: PromoStrip(promotion: promotion!),
              ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: side),
              child: Text(
                'Pick a service',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: 12),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              child: compact
                  ? _ServiceRow(
                      key: const ValueKey('row'),
                      services: services,
                      onOpen: onOpen,
                      cardHeight: cardHeight,
                    )
                  : _ServiceGrid(
                      key: const ValueKey('grid'),
                      services: services,
                      onOpen: onOpen,
                      cardHeight: cardHeight,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Our own grab handle: a bar that bends into an arrow showing which way the
/// sheet can go (up when low, flat in the middle, down when full).
class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key, required this.position, required this.onTap});

  static const height = 30.0;

  /// -1 (low) .. 0 (middle) .. 1 (full).
  final double position;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: position > 0.5 ? 'Show the map' : 'Show more',
      child: GestureDetector(
        key: const Key('sheet-handle'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: height,
          child: Center(
            child: CustomPaint(
              size: const Size(44, 12),
              painter: _HandlePainter(position),
            ),
          ),
        ),
      ),
    );
  }
}

class _HandlePainter extends CustomPainter {
  const _HandlePainter(this.position);

  final double position;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    final bend = 3.5 * position.clamp(-1.0, 1.0);
    final paint = Paint()
      ..color = AppColors.text
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // A long bar with a separate dot at each end.
    canvas.drawPath(
      Path()
        ..moveTo(11, mid - bend)
        ..lineTo(size.width / 2, mid + bend)
        ..lineTo(size.width - 11, mid - bend),
      paint,
    );
    for (final x in [1.0, size.width - 1]) {
      canvas.drawCircle(
        Offset(x, mid - bend * 1.5),
        2.5,
        Paint()..color = AppColors.text,
      );
    }
  }

  @override
  bool shouldRepaint(_HandlePainter old) => old.position != position;
}

const _gap = 14.0;
const _leftRound = BorderRadius.only(
  topLeft: Radius.circular(36),
  topRight: Radius.circular(16),
  bottomRight: Radius.circular(36),
  bottomLeft: Radius.circular(16),
);
const _rightRound = BorderRadius.only(
  topLeft: Radius.circular(16),
  topRight: Radius.circular(36),
  bottomRight: Radius.circular(16),
  bottomLeft: Radius.circular(36),
);

/// One row, two cards plus a peek of the third, swiping sideways.
class _ServiceRow extends StatelessWidget {
  const _ServiceRow({
    super.key,
    required this.services,
    required this.onOpen,
    required this.cardHeight,
  });

  final double cardHeight;

  final List<ServiceType> services;
  final ValueChanged<ServiceType> onOpen;

  /// How much of the third card shows, to say "swipe for more".
  static const _peek = 30.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width =
            (constraints.maxWidth - HomeSheet.side - _gap * 2 - _peek) / 2;
        return SingleChildScrollView(
          key: const Key('service-scroller'),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: HomeSheet.side),
          child: Row(
            children: [
              for (var i = 0; i < services.length; i++) ...[
                if (i > 0) const SizedBox(width: _gap),
                SizedBox(
                  width: width < 0 ? 0 : width,
                  child: ServiceCard(
                    size: cardHeight,
                    service: services[i],
                    borderRadius: i.isEven ? _leftRound : _rightRound,
                    onTap: () => onOpen(services[i]),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// All the services, two to a row.
class _ServiceGrid extends StatelessWidget {
  const _ServiceGrid({
    super.key,
    required this.services,
    required this.onOpen,
    required this.cardHeight,
  });

  final double cardHeight;

  final List<ServiceType> services;
  final ValueChanged<ServiceType> onOpen;

  @override
  Widget build(BuildContext context) {
    Widget card(int i) => Expanded(
      child: i < services.length
          ? ServiceCard(
              size: cardHeight,
              service: services[i],
              // opposite corners mirror across the grid
              borderRadius: (i == 0 || i == 3) ? _leftRound : _rightRound,
              onTap: () => onOpen(services[i]),
            )
          : const SizedBox.shrink(),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: HomeSheet.side),
      child: Column(
        children: [
          for (var row = 0; row < services.length; row += 2) ...[
            if (row > 0) const SizedBox(height: _gap),
            Row(
              children: [
                card(row),
                const SizedBox(width: _gap),
                card(row + 1),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A slim promotion row. Not shown at all when there are no promotions.
class PromoStrip extends StatelessWidget {
  const PromoStrip({super.key, required this.promotion});

  static const height = 66.0;

  final Promotion promotion;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [AppColors.cardTop, AppColors.cardBottom],
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.card_giftcard_rounded, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  promotion.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  promotion.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppColors.onLight,
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Promo codes are coming soon.')),
            ),
            child: Text(promotion.cta),
          ),
        ],
      ),
    );
  }
}
