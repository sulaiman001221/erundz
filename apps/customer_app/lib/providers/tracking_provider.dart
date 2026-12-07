import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/env.dart';
import '../data/tracking_repository.dart';
import '../models/tracking_models.dart';
import 'live_refresh_provider.dart';

final trackingRepositoryProvider = Provider<TrackingRepository>(
  (ref) => SupabaseTrackingRepository(Supabase.instance.client),
);

/// The order's history for the timeline, live. Closing the screen that watches
/// it cancels the subscription.
final orderEventsProvider = StreamProvider.autoDispose
    .family<List<OrderEvent>, String>((ref, orderId) {
      ref.watch(liveRefreshProvider);
      return ref.watch(trackingRepositoryProvider).watchEvents(orderId);
    });

/// The provider's position, live (null until the first fix).
final providerLocationProvider = StreamProvider.autoDispose
    .family<ProviderLocation?, String>((ref, orderId) {
      ref.watch(liveRefreshProvider);
      return ref
          .watch(trackingRepositoryProvider)
          .watchProviderLocation(orderId);
    });

/// Asks "can we reach the server?". Overridden in tests.
typedef ReachabilityProbe = Future<bool> Function();

final reachabilityProbeProvider = Provider<ReachabilityProbe>((ref) {
  final host = Uri.tryParse(Env.supabaseUrl)?.host ?? '';
  return () async {
    if (host.isEmpty) return true;
    try {
      final found = await InternetAddress.lookup(
        host,
      ).timeout(const Duration(seconds: 3));
      return found.isNotEmpty;
    } catch (_) {
      return false;
    }
  };
});

/// Whether the internet is reachable, checked every few seconds while
/// something is watching. The first value arrives straight away; the checks
/// stop (and their timer is cancelled) when nothing watches any more.
final reachabilityProvider = StreamProvider.autoDispose<bool>((ref) {
  final probe = ref.watch(reachabilityProbeProvider);
  final controller = StreamController<bool>();
  Timer? timer;
  var alive = true;

  Future<void> check() async {
    final ok = await probe();
    if (!alive) return;
    controller.add(ok);
    timer = Timer(const Duration(seconds: 4), check);
  }

  ref.onDispose(() {
    alive = false;
    timer?.cancel();
    controller.close();
  });
  check();
  return controller.stream;
});
