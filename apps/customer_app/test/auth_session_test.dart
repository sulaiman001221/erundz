import 'dart:async';

import 'package:erundz/data/auth_session_stream.dart';
import 'package:erundz/utils/error_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Session _session(String userId) => Session(
  accessToken: 'token',
  tokenType: 'bearer',
  user: User(
    id: userId,
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: '2026-12-07T00:00:00Z',
  ),
);

const _wait = Duration(milliseconds: 80);

/// Drives [authUserIds] the way Supabase would, and records what comes out.
class _Auth {
  _Auth({this.stored, this.expired = false}) {
    _sub = authUserIds(
      events.stream,
      storedUserId: () => stored,
      storedIsExpired: () => expired,
      refreshWait: _wait,
    ).listen(seen.add, onError: (Object e) => errors.add(e));
  }

  String? stored;
  bool expired;
  final events = StreamController<AuthState>();
  final seen = <String?>[];
  final errors = <Object>[];
  late final StreamSubscription<String?> _sub;

  Future<void> emit(AuthChangeEvent event, [String? userId]) async {
    events.add(AuthState(event, userId == null ? null : _session(userId)));
    await pumpEventQueue();
  }

  /// What Supabase does when a refresh can't reach the server.
  Future<void> networkFailure() async {
    events.addError(AuthRetryableFetchException(message: 'Failed host lookup'));
    await pumpEventQueue();
  }

  Future<void> close() => _sub.cancel();
}

void main() {
  group('signed in', () {
    test('a network failure is not a sign-out (the reported bug)', () async {
      final auth = _Auth(stored: 'u1');
      await pumpEventQueue();
      await auth.networkFailure();
      await auth.networkFailure();

      expect(auth.seen, ['u1'], reason: 'never bounced to the login screen');
      expect(auth.errors, isEmpty, reason: 'errors never reach the app');

      await auth.emit(AuthChangeEvent.tokenRefreshed, 'u1');
      expect(auth.seen, ['u1'], reason: 'same user, nothing to redraw');
      await auth.close();
    });

    test('a real sign-out does sign out', () async {
      final auth = _Auth(stored: 'u1');
      await pumpEventQueue();
      await auth.emit(AuthChangeEvent.signedOut);
      expect(auth.seen, ['u1', null]);
      await auth.close();
    });
  });

  group('signed out', () {
    test('shows login straight away, then follows a sign-in', () async {
      final auth = _Auth();
      await pumpEventQueue();
      expect(auth.seen, [null]);
      await auth.emit(AuthChangeEvent.initialSession);
      await auth.networkFailure();
      await auth.emit(AuthChangeEvent.signedIn, 'u2');
      expect(auth.seen, [null, 'u2']);
      await auth.close();
    });
  });

  group('app opened with an expired saved login', () {
    test('decides nothing until the refresh answers', () async {
      final auth = _Auth(stored: 'u1', expired: true);
      await pumpEventQueue();
      await auth.emit(AuthChangeEvent.initialSession, 'u1');
      expect(auth.seen, isEmpty);

      await auth.emit(AuthChangeEvent.tokenRefreshed, 'u1');
      expect(auth.seen, ['u1']);
      await auth.close();
    });

    test('revoked by the server: login only, home never flashes', () async {
      final auth = _Auth(stored: 'u1', expired: true);
      await pumpEventQueue();
      auth.stored = null;
      await auth.emit(AuthChangeEvent.signedOut);
      await Future<void>.delayed(_wait * 2);
      expect(auth.seen, [null]);
      await auth.close();
    });

    test('offline: stays signed in as soon as the refresh fails', () async {
      final auth = _Auth(stored: 'u1', expired: true);
      await pumpEventQueue();
      await auth.networkFailure();
      expect(auth.seen, ['u1']);
      await auth.close();
    });

    test('no answer at all: stays signed in after a short wait', () async {
      final auth = _Auth(stored: 'u1', expired: true);
      await pumpEventQueue();
      expect(auth.seen, isEmpty);
      await Future<void>.delayed(_wait * 2);
      expect(auth.seen, ['u1']);
      await auth.close();
    });
  });

  group('sign-in error messages', () {
    test('no connection says so, not "wrong code"', () {
      final text = authErrorText(AuthRetryableFetchException());
      expect(text, contains("can't reach Erundz"));
      expect(text, contains('connection'));
    });

    test('a wrong code still says the code was wrong', () {
      expect(
        authErrorText(const AuthException('nope', code: 'invalid_credentials')),
        contains("code didn't work"),
      );
    });
  });
}
