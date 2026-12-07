import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// The signed-in user id over time (null = signed out), from Supabase's auth
/// events.
///
/// When a token refresh can't reach the server (no network, project asleep)
/// Supabase keeps the session and reports a stream ERROR. That is not a
/// sign-out, so errors never leave this stream: only an event that carries no
/// session signs the user out.
///
/// If the saved login has expired by the time the app opens, nothing is emitted
/// until the refresh answers (or [refreshWait] passes), so a login the server
/// has revoked goes straight to the login screen without showing home first.
Stream<String?> authUserIds(
  Stream<AuthState> changes, {
  required String? Function() storedUserId,
  required bool Function() storedIsExpired,
  Duration refreshWait = const Duration(seconds: 4),
}) {
  late final StreamController<String?> out;
  StreamSubscription<AuthState>? subscription;
  Timer? fallback;
  var emitted = false;
  String? last;

  void emit(String? id) {
    fallback?.cancel();
    if (emitted && last == id) return;
    emitted = true;
    last = id;
    out.add(id);
  }

  out = StreamController<String?>(
    onListen: () {
      final stored = storedUserId();
      final waiting = stored != null && storedIsExpired();
      if (waiting) {
        // Offline and silent: trust the saved login rather than wait forever.
        fallback = Timer(refreshWait, () => emit(storedUserId()));
      } else {
        emit(stored);
      }
      subscription = changes.listen(
        (state) {
          // The startup event only repeats the expired session: not an answer.
          if (waiting &&
              !emitted &&
              state.event == AuthChangeEvent.initialSession) {
            return;
          }
          emit(state.session?.user.id);
        },
        onError: (Object _) {
          // Couldn't reach the server: stay signed in as we were.
          if (!emitted) emit(storedUserId());
        },
      );
    },
    onCancel: () {
      fallback?.cancel();
      return subscription?.cancel();
    },
  );
  return out.stream;
}
