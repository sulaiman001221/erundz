import 'package:flutter/material.dart';

import '../models/request_model.dart';
import '../models/rider_model.dart';
import '../utils/app_theme.dart';

const _dark = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [AppColors.cardTop, AppColors.cardBottom],
);

/// A small version of the home page's service card: the illustration on dark.
class ServiceThumb extends StatelessWidget {
  const ServiceThumb({super.key, required this.service, this.size = 66});

  final ServiceType service;
  final double size;

  @override
  Widget build(BuildContext context) {
    // The Receive art is cut off on its right and bottom, so it sits flush
    // against those two edges.
    final cropped = service == ServiceType.receive;
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      padding: cropped
          ? const EdgeInsets.only(left: 4, top: 4)
          : const EdgeInsets.all(4),
      decoration: BoxDecoration(
        gradient: _dark,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(size * 0.36),
          topRight: Radius.circular(size * 0.16),
          bottomRight: Radius.circular(size * 0.36),
          bottomLeft: Radius.circular(size * 0.16),
        ),
      ),
      child: Image.asset(
        service.asset,
        fit: BoxFit.contain,
        alignment: cropped ? Alignment.bottomRight : Alignment.center,
        cacheWidth: 260,
      ),
    );
  }
}

/// The rider's photo, or their initial.
class RiderAvatar extends StatelessWidget {
  const RiderAvatar({super.key, required this.rider, this.size = 66});

  final Rider rider;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initial = Center(
      child: Text(
        rider.firstName.characters.first.toUpperCase(),
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.42,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    final url = rider.pictureUrl;
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: _dark),
      child: url == null
          ? initial
          : Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => initial,
            ),
    );
  }
}
