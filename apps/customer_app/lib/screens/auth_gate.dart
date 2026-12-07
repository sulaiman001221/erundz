import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/auth_provider.dart';
import 'app_shell.dart';
import 'login_screen.dart';

/// Shows the login flow when signed out and the app when signed in. It reacts
/// to the session stream, so logging out from anywhere lands back here.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    return session.when(
      skipLoadingOnReload: true,
      skipError: true,
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      // A problem talking to the server is not a sign-out.
      error: (_, _) => ref.read(authProvider).currentUserId == null
          ? const LoginScreen()
          : const AppShell(),
      data: (userId) => userId == null ? const LoginScreen() : const AppShell(),
    );
  }
}
