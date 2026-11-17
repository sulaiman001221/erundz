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

  /// Google Places key (the same one as the Maps key in AndroidManifest). It
  /// comes from the gitignored dart_define.json at build time, never from
  /// source. Restrict it in Google Cloud to this app's package + SHA-1.
  static const googleMapsApiKey = String.fromEnvironment('GOOGLE_MAPS_API_KEY');

  /// SHA-1 of the certificate this build is signed with. Google checks it
  /// against the key's Android-app restriction (debug and release differ).
  static const androidCertSha1 = String.fromEnvironment('ANDROID_CERT_SHA1');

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
