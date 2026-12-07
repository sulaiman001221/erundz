import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/env.dart';
import '../data/auth_repository.dart';
import 'tracking_provider.dart';

/// True when the dev-only "any number, any code" login is active. Overridden
/// in tests.
final devAuthActiveProvider = Provider<bool>((ref) => Env.devAuthEnabled);

/// Phone login/logout. Overridden in tests with a fake.
final authProvider = Provider<AuthRepository>((ref) {
  final client = Supabase.instance.client;
  if (ref.watch(devAuthActiveProvider)) {
    return DevAuthRepository(
      client,
      password: Env.devAuthPassword,
      serverReachable: ref.watch(reachabilityProbeProvider),
    );
  }
  return SupabaseAuthRepository(client);
});

/// The signed-in user's id, or null when logged out. Drives the auth gate and
/// every per-user provider below.
final sessionProvider = StreamProvider<String?>(
  (ref) => ref.watch(authProvider).userIdChanges,
);
