import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/user_model.dart';

abstract class ProfileRepository {
  Future<UserModel?> fetch(String userId);

  /// Only these columns are writable by the client (enforced by column grants).
  Future<UserModel> update(
    String userId, {
    required String firstName,
    required String lastName,
    required String email,
  });
}

class SupabaseProfileRepository implements ProfileRepository {
  SupabaseProfileRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<UserModel?> fetch(String userId) async {
    final row = await _client
        .from('users')
        .select()
        .eq('id', userId)
        .maybeSingle();
    return row == null ? null : UserModel.fromJson(row);
  }

  @override
  Future<UserModel> update(
    String userId, {
    required String firstName,
    required String lastName,
    required String email,
  }) async {
    final row = await _client
        .from('users')
        .update({
          'first_name': firstName.trim().isEmpty ? null : firstName.trim(),
          'last_name': lastName.trim().isEmpty ? null : lastName.trim(),
          'email': email.trim().isEmpty ? null : email.trim(),
        })
        .eq('id', userId)
        .select()
        .single();
    return UserModel.fromJson(row);
  }
}
