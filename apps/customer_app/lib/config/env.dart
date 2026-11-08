import 'package:flutter/foundation.dart';

/// Build-time config, passed with `--dart-define-from-file=dart_define.json`.
/// The publishable key is safe to ship in the app; never put the secret key
/// here.
class Env {
  Env._();

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  static const _devAuthFlag = bool.fromEnvironment('DEV_AUTH_BYPASS');
  static const devAuthPassword = String.fromEnvironment('DEV_AUTH_PASSWORD');

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;

  /// Dev-only login: any number and any code signs in (no SMS). Needs the flag
  /// AND a password, and can never be on in a release build, so a store build
  /// always uses real OTP.
  static bool get devAuthEnabled =>
      !kReleaseMode && _devAuthFlag && devAuthPassword.isNotEmpty;
}
