import 'package:flutter/material.dart';

import '../models/request_model.dart';
import '../utils/app_theme.dart';

/// Home tile: dark blob with the rider illustration inside it (so the riders'
/// white helmets stay visible on the white panel), white label and underline.
class ServiceCard extends StatelessWidget {
  const ServiceCard({
    super.key,
    required this.service,
    required this.onTap,
    required this.borderRadius,
    this.size = height,
  });

  static const height = 158.0;

  /// Shorter on small screens, so all four still fit.
  final double size;

  final ServiceType service;
  final VoidCallback onTap;
  final BorderRadius borderRadius;

  bool get _cropped => service == ServiceType.receive;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: service.label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: size,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.cardTop, AppColors.cardBottom],
            ),
          ),
          child: Stack(
            children: [
              const Positioned(
                right: -18,
                bottom: -22,
                child: _Bubble(size: 84),
              ),
              const Positioned(left: 18, bottom: 4, child: _Bubble(size: 36)),
              Positioned(
                top: 8,
                left: 4,
                // The Receive art is cut off on its right and bottom: the hand
                // comes in from the card's edge, and the bottom fades away.
                right: _cropped ? 0 : 4,
                bottom: _cropped ? 36 : 42,
                child: _FadeBottom(
                  enabled: _cropped,
                  child: Image.asset(
                    service.asset,
                    fit: BoxFit.contain,
                    alignment: _cropped
                        ? Alignment.centerRight
                        : Alignment.center,
                    cacheWidth: 420,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 10,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      service.label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Container(
                      width: 28,
                      height: 3,
                      decoration: BoxDecoration(
                        color: service.accent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FadeBottom extends StatelessWidget {
  const _FadeBottom({required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.white, Colors.white, Colors.transparent],
        stops: [0, 0.78, 1],
      ).createShader(bounds),
      child: child,
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
    );
  }
}
