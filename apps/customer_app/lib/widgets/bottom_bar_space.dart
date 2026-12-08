import 'package:flutter/material.dart';

import '../utils/app_theme.dart';

/// Keeps the whole app above Android's bottom bar: a solid strip sits behind the
/// system buttons, so anything scrolled passes out of sight under it.
///
/// It wraps the navigator, which covers every page and bottom sheet at once.
/// Below it the bottom padding is zero, so screens don't leave the gap twice.
class BottomBarSpace extends StatelessWidget {
  const BottomBarSpace({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // Zero while the keyboard is up, which covers the bar anyway.
    final bar = media.padding.bottom;

    return Column(
      children: [
        Expanded(
          child: MediaQuery(
            data: media.copyWith(
              size: Size(media.size.width, media.size.height - bar),
              padding: media.padding.copyWith(bottom: 0),
              viewPadding: media.viewPadding.copyWith(bottom: 0),
            ),
            child: child,
          ),
        ),
        // The colour of the home sheet and other sheets, so they run into it.
        ColoredBox(
          key: const Key('bottom-bar-space'),
          color: AppColors.surface,
          child: SizedBox(width: double.infinity, height: bar),
        ),
      ],
    );
  }
}
