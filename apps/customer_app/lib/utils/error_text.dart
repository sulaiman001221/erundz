import 'package:supabase_flutter/supabase_flutter.dart';

/// Plain-language message for a sign-in failure. Never shows raw server text.
String authErrorText(Object error) {
  if (error is AuthException) {
    final code = error.code ?? '';
    final status = error.statusCode ?? '';
    if (code.contains('rate_limit') || status == '429') {
      return 'Too many attempts. Please wait a minute and try again.';
    }
    if (code == 'otp_expired') {
      return 'That code has expired. Request a new one.';
    }
    if (code == 'otp_disabled' || code == 'sms_send_failed') {
      return 'We couldn\'t send the code. Please try again shortly.';
    }
    if (code.contains('otp') || code == 'invalid_credentials') {
      return 'That code didn\'t work. Check it and try again.';
    }
  }
  return 'Something went wrong. Check your connection and try again.';
}
