import 'package:flutter/material.dart';

import '../utils/app_theme.dart';
import '../utils/dates.dart';

/// Pickup (ring) joined to drop-off (square) by a dotted road.
class RouteLadder extends StatelessWidget {
  const RouteLadder({
    super.key,
    required this.from,
    required this.to,
    this.fromTime,
    this.toTime,
    this.onDark = false,
    this.maxLines = 3,
  });

  final String from;
  final String to;

  /// When the parcel was picked up and dropped off, if it has been.
  final DateTime? fromTime;
  final DateTime? toTime;
  final bool onDark;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final ink = onDark ? Colors.white : AppColors.text;
    final faded = onDark ? Colors.white54 : AppColors.gray;

    Widget stop(String address, DateTime? time, {required bool first}) {
      final marker = Container(
        width: 11,
        height: 11,
        margin: const EdgeInsets.only(top: 4),
        decoration: BoxDecoration(
          shape: first ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: first ? null : BorderRadius.circular(2),
          color: first ? null : ink,
          border: first ? Border.all(color: ink, width: 3) : null,
        ),
      );
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 14,
              child: Column(
                children: [
                  marker,
                  if (first)
                    Expanded(
                      child: CustomPaint(
                        size: const Size(2, double.infinity),
                        painter: DottedLine(faded),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: first ? 14 : 0),
                child: Text(
                  address,
                  maxLines: maxLines,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: ink,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ),
            ),
            if (time != null) ...[
              const SizedBox(width: 10),
              Text(clockTime(time), style: TextStyle(color: faded)),
            ],
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        stop(from, fromTime, first: true),
        stop(to, toTime, first: false),
      ],
    );
  }
}

/// A vertical dotted line, centred in whatever space it is given.
class DottedLine extends CustomPainter {
  const DottedLine(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var y = 4.0; y < size.height - 1; y += 6) {
      canvas.drawCircle(Offset(size.width / 2, y), 1.2, paint);
    }
  }

  @override
  bool shouldRepaint(DottedLine old) => old.color != color;
}
