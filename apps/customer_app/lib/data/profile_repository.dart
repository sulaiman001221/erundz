import 'dart:typed_data';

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

  /// Uploads a new profile photo, or removes the current one when [bytes] is
  /// null. The old file is deleted either way.
  Future<UserModel> setPhoto(UserModel user, Uint8List? bytes);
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

  static const _bucket = 'avatars';

  @override
  Future<UserModel> setPhoto(UserModel user, Uint8List? bytes) async {
    final files = _client.storage.from(_bucket);
    String? url;
    if (bytes != null) {
      final (extension, type) = imageKind(bytes);
      // A new name each time, so no cache keeps showing the old picture.
      final path =
          '${user.id}/${DateTime.now().millisecondsSinceEpoch}.$extension';
      await files.uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: type),
      );
      url = files.getPublicUrl(path);
    }
    final row = await _client
        .from('users')
        .update({'profile_picture_url': url})
        .eq('id', user.id)
        .select()
        .single();

    final old = user.profilePictureUrl?.split('/$_bucket/').last;
    if (old != null) {
      // Tidying up: the new photo is saved whether or not this works.
      try {
        await files.remove([old]);
      } catch (_) {}
    }
    return UserModel.fromJson(row);
  }
}

/// (file extension, content type) from the first bytes of an image.
(String, String) imageKind(Uint8List bytes) {
  if (bytes.length > 3 && bytes[0] == 0x89 && bytes[1] == 0x50) {
    return ('png', 'image/png');
  }
  if (bytes.length > 11 && bytes[0] == 0x52 && bytes[8] == 0x57) {
    return ('webp', 'image/webp');
  }
  return ('jpg', 'image/jpeg');
}
