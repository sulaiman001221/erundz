import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_session_stream.dart';

/// Phone-OTP authentication. Supabase owns the session; `userIdChanges` emits
/// the signed-in user id (or null) now and on every change.
abstract class AuthRepository {
  String? get currentUserId;
  Stream<String?> get userIdChanges;
  Future<void> sendOtp(String e164Phone);
  Future<void> verifyOtp(String e164Phone, String code);
  Future<void> signOut();
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  GoTrueClient get _auth => _client.auth;

  @override
  String? get currentUserId => _auth.currentUser?.id;

  @override
  Stream<String?> get userIdChanges => authUserIds(
    _auth.onAuthStateChange,
    storedUserId: () => currentUserId,
    storedIsExpired: () => _auth.currentSession?.isExpired ?? false,
  );

  @override
  Future<void> sendOtp(String e164Phone) =>
      _auth.signInWithOtp(phone: e164Phone, shouldCreateUser: true);

  @override
  Future<void> verifyOtp(String e164Phone, String code) =>
      _auth.verifyOTP(phone: e164Phone, token: code, type: OtpType.sms);

  @override
  Future<void> signOut() => _auth.signOut();
}

/// DEV ONLY: any number and any code signs in; no SMS is sent. The number
/// becomes a real phone account protected by a shared dev password, so the
/// same number always returns to the same data. Only built when
/// `Env.devAuthEnabled` (never in release builds). Remove with the real-SMS
/// stage; see "Before launch" in the README.
class DevAuthRepository extends SupabaseAuthRepository {
  DevAuthRepository(
    super.client, {
    required this.password,
    required this.serverReachable,
  });

  final String password;
  final Future<bool> Function() serverReachable;

  /// No SMS in dev, but if the server can't be reached, say so here instead of
  /// letting the customer find out on the code screen.
  @override
  Future<void> sendOtp(String e164Phone) async {
    if (!await serverReachable()) throw AuthRetryableFetchException();
  }

  @override
  Future<void> verifyOtp(String e164Phone, String code) async {
    try {
      await _auth.signInWithPassword(phone: e164Phone, password: password);
    } on AuthException catch (e) {
      if (e.code != 'invalid_credentials') rethrow;
      // First time this number is used: create it (phone autoconfirm is on).
      await _auth.signUp(phone: e164Phone, password: password);
    }
  }
}
