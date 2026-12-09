import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/profile_repository.dart';
import '../models/user_model.dart';
import 'auth_provider.dart';

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => SupabaseProfileRepository(Supabase.instance.client),
);

/// The signed-in customer's profile row (null while logged out).
final userProvider = AsyncNotifierProvider<UserNotifier, UserModel?>(
  UserNotifier.new,
);

class UserNotifier extends AsyncNotifier<UserModel?> {
  @override
  Future<UserModel?> build() async {
    final userId = ref.watch(sessionProvider).value;
    if (userId == null) return null;
    return ref.read(profileRepositoryProvider).fetch(userId);
  }

  Future<void> saveProfile({
    required String firstName,
    required String lastName,
    required String email,
  }) async {
    final userId = ref.read(sessionProvider).value;
    if (userId == null) return;
    final updated = await ref
        .read(profileRepositoryProvider)
        .update(userId, firstName: firstName, lastName: lastName, email: email);
    state = AsyncData(updated);
  }

  /// Null removes the photo.
  Future<void> setPhoto(Uint8List? bytes) async {
    final user = state.value;
    if (user == null) return;
    final updated = await ref
        .read(profileRepositoryProvider)
        .setPhoto(user, bytes);
    state = AsyncData(updated);
  }
}
