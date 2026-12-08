import 'package:flutter/material.dart';

import '../utils/geo.dart';

/// Rebuilds [builder] with a point that glides smoothly to each new [target]
/// instead of jumping. Used for the rider marker on every map.
class GlidingPoint extends StatefulWidget {
  const GlidingPoint({
    super.key,
    required this.target,
    required this.builder,
    this.route = const [],
  });

  final GeoPoint? target;

  /// The road to follow between positions.
  final List<GeoPoint> route;
  final Widget Function(BuildContext context, GeoPoint? shown, double? heading)
  builder;

  /// A little under the 2 s between position updates, so the marker is still
  /// moving when the next one arrives.
  static const duration = Duration(milliseconds: 1900);

  /// Redraw at most this often: the map plugin crosses a platform channel for
  /// every marker update.
  static const minRepaintGap = Duration(milliseconds: 66);

  @override
  State<GlidingPoint> createState() => _GlidingPointState();
}

class _GlidingPointState extends State<GlidingPoint>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final _glide = MarkerGlide();
  DateTime _lastPaint = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: GlidingPoint.duration,
    )..addListener(_onTick);
    final target = widget.target;
    if (target != null) _glide.moveTo(target, route: widget.route);
  }

  @override
  void didUpdateWidget(GlidingPoint old) {
    super.didUpdateWidget(old);
    final target = widget.target;
    if (target != null && target != old.target) {
      _glide.moveTo(target, route: widget.route);
      _controller.forward(from: 0);
    }
  }

  void _onTick() {
    final now = DateTime.now();
    final finished = _controller.value >= 1;
    if (!finished && now.difference(_lastPaint) < GlidingPoint.minRepaintGap) {
      return;
    }
    _lastPaint = now;
    setState(() => _glide.update(_controller.value));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    widget.target == null ? null : _glide.shown,
    _glide.heading,
  );
}
