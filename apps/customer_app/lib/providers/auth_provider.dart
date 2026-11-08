import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/auth_repository.dart';

/// Phone OTP login/logout. Overridden in tests with a fake.
final authProvider = Provider<AuthRepository>(
  (ref) => SupabaseAuthRepository(Supabase.instance.client),
);

/// The signed-in user's id, or null when logged out. Drives the auth gate and
/// every per-user provider below.
final sessionProvider = StreamProvider<String?>(
  (ref) => ref.watch(authProvider).userIdChanges,
);
