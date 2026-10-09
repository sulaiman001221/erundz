import 'package:flutter/material.dart';

import '../models/request_model.dart';
import '../utils/app_theme.dart';

/// Home-screen tile: purple blob, rider illustration breaking out of the top,
/// white label with a coloured underline.
class ServiceCard extends StatelessWidget {
  const ServiceCard({
    super.key,
    required this.service,
    required this.onTap,
    required this.borderRadius,
  });

  final ServiceType service;
  final VoidCallback onTap;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: service.label,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          height: 176,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                top: 34,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: borderRadius,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppColors.purpleLight, AppColors.purple],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.purple.withValues(alpha: 0.25),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: borderRadius,
                    child: Stack(
                      children: [
                        Positioned(
                          right: -18,
                          bottom: -22,
                          child: _Bubble(size: 84),
                        ),
                        Positioned(
                          left: 18,
                          bottom: 4,
                          child: _Bubble(size: 36),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 132,
                child: Image.asset(
                  service.asset,
                  fit: BoxFit.contain,
                  cacheWidth: 420,
                  filterQuality: FilterQuality.medium,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 14,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      service.label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: 30,
                      height: 4,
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
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
    );
  }
}
