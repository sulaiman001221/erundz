import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bump this to make every live stream (requests, orders, order events,
/// provider locations) drop its subscription, subscribe again and refetch the
/// latest rows. Used when the connection comes back, so a gap in Realtime can
/// never leave the screen showing stale state.
final liveRefreshProvider = NotifierProvider<LiveRefresh, int>(LiveRefresh.new);

class LiveRefresh extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}
