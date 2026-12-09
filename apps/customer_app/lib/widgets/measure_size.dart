import 'package:flutter/widgets.dart';

/// Reports how big its child is, now and whenever that changes. The home page
/// uses it to keep the map's picture clear of the panel at the bottom.
class MeasureSize extends StatefulWidget {
  const MeasureSize({super.key, required this.onChange, required this.child});

  final ValueChanged<Size> onChange;
  final Widget child;

  @override
  State<MeasureSize> createState() => _MeasureSizeState();
}

class _MeasureSizeState extends State<MeasureSize> {
  Size? _last;

  void _measure() {
    if (!mounted) return;
    final size = context.size;
    if (size == null || size == _last) return;
    _last = size;
    widget.onChange(size);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
        return true;
      },
      child: SizeChangedLayoutNotifier(child: widget.child),
    );
  }
}
