import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/live_refresh_provider.dart';
import '../providers/order_provider.dart';
import '../providers/request_provider.dart';
import '../providers/tracking_provider.dart';

/// Keeps the live data honest across connection drops. When the internet comes
/// back it makes every live stream resubscribe and refetch; and if a stream is
/// stuck in an error while we're online, it keeps retrying.
class ConnectionWatcher extends ConsumerStatefulWidget {
  const ConnectionWatcher({super.key, required this.child});

  final Widget child;

  static const retryEvery = Duration(seconds: 6);

  @override
  ConsumerState<ConnectionWatcher> createState() => _ConnectionWatcherState();
}

class _ConnectionWatcherState extends ConsumerState<ConnectionWatcher> {
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    _retry = Timer.periodic(ConnectionWatcher.retryEvery, (_) {
      final online = ref.read(reachabilityProvider).value ?? false;
      final stuck =
          ref.read(requestsProvider).hasError ||
          ref.read(ordersProvider).hasError;
      if (online && stuck) ref.read(liveRefreshProvider.notifier).bump();
    });
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<bool>>(reachabilityProvider, (previous, next) {
      if (previous?.value == false && next.value == true) {
        ref.read(liveRefreshProvider.notifier).bump();
      }
    });
    return widget.child;
  }
}
