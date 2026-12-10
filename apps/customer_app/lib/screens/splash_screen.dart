import 'package:flutter/material.dart';

import '../utils/app_theme.dart';
import '../widgets/brand.dart';

/// Plays the opening animation, then fades into [child] (the app).
/// People who turn animations off in system settings go straight in.
class SplashGate extends StatefulWidget {
  const SplashGate({super.key, required this.child});

  final Widget child;

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: _done
          ? KeyedSubtree(key: const ValueKey('app'), child: widget.child)
          : SplashScreen(
              key: const ValueKey('splash'),
              onFinished: () {
                if (mounted) setState(() => _done = true);
              },
            ),
    );
  }
}

/// The "E" sweeps in from the left, then the name and the tagline settle
/// under it. White, to carry on from the phone's own launch screen.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onFinished});

  final VoidCallback onFinished;

  static const duration = Duration(milliseconds: 2300);

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: SplashScreen.duration,
  );

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(widget.onFinished);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Animation<double> _span(
    double from,
    double to, [
    Curve curve = Curves.easeOutCubic,
  ]) => CurvedAnimation(
    parent: _c,
    curve: Interval(from, to, curve: curve),
  );

  @override
  Widget build(BuildContext context) {
    final sweep = _span(0.0, 0.42);
    final settle = _span(0.0, 0.5, Curves.easeOutBack);
    final name = _span(0.38, 0.65);
    final tagline = _span(0.55, 0.8);

    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Opacity(
                opacity: Curves.easeIn.transform((_c.value / 0.12).clamp(0, 1)),
                child: Transform.scale(
                  scale: 0.86 + 0.14 * settle.value,
                  child: ClipRect(
                    clipper: _SweepClipper(sweep.value),
                    child: const LogoMark(width: 132, color: AppColors.text),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Opacity(
                opacity: name.value,
                child: Transform.translate(
                  offset: Offset(0, 14 * (1 - name.value)),
                  child: const Text(
                    'Erundz',
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
                      color: AppColors.text,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Opacity(
                opacity: tagline.value,
                child: Transform.translate(
                  offset: Offset(0, 8 * (1 - tagline.value)),
                  child: const Text(
                    'Get It Done Your Way',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.grayText,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows the left [share] of the child, revealing it like a wipe.
class _SweepClipper extends CustomClipper<Rect> {
  const _SweepClipper(this.share);

  final double share;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * share, size.height);

  @override
  bool shouldReclip(_SweepClipper old) => old.share != share;
}
