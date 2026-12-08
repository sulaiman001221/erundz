import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../utils/app_theme.dart';

/// One thing still worth adding to the profile.
typedef SetupStep = ({String title, bool done, VoidCallback onTap});

/// A ring that fills as the profile does, and the next thing to add. Shows
/// nothing once every step is done.
class SetupCard extends StatelessWidget {
  const SetupCard({super.key, required this.steps});

  final List<SetupStep> steps;

  @override
  Widget build(BuildContext context) {
    final done = steps.where((s) => s.done).length;
    if (done == steps.length) return const SizedBox.shrink();
    final next = steps.firstWhere((s) => !s.done);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        key: const Key('setup-card'),
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: next.onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
            child: Row(
              children: [
                SizedBox(
                  width: 50,
                  height: 50,
                  child: CustomPaint(
                    painter: _Ring(done: done, total: steps.length),
                    child: Center(
                      child: Text(
                        '$done/${steps.length}',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Finish setting up',
                        style: TextStyle(
                          color: AppColors.grayText,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        next.title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward_rounded),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One arc per step, with a small gap between them.
class _Ring extends CustomPainter {
  const _Ring({required this.done, required this.total});

  final int done;
  final int total;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 5.0;
    const gap = 0.22; // radians
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final sweep = 2 * math.pi / total;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < total; i++) {
      paint.color = i < done ? AppColors.text : AppColors.surfaceHigh;
      canvas.drawArc(
        rect,
        -math.pi / 2 + i * sweep + gap / 2,
        sweep - gap,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Ring old) => old.done != done || old.total != total;
}
