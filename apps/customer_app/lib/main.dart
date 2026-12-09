import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/env.dart';
import 'screens/auth_gate.dart';
import 'screens/splash_screen.dart';
import 'utils/app_theme.dart';
import 'widgets/bottom_bar_space.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(AppTheme.overlayStyle);

  if (!Env.isConfigured) {
    runApp(const _MissingConfigApp());
    return;
  }

  await Supabase.initialize(
    url: Env.supabaseUrl,
    publishableKey: Env.supabasePublishableKey,
  );
  runApp(const ProviderScope(child: ErundzApp()));
}

class ErundzApp extends StatelessWidget {
  const ErundzApp({super.key, this.splash = true});

  /// The opening animation. Tests turn it off.
  final bool splash;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Erundz',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.overlayStyle,
        child: BottomBarSpace(child: child!),
      ),
      home: splash ? const SplashGate(child: AuthGate()) : const AuthGate(),
    );
  }
}

/// Shown when the app was built without --dart-define-from-file.
class _MissingConfigApp extends StatelessWidget {
  const _MissingConfigApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'This build is missing its Supabase settings.\n\n'
              'Run with --dart-define-from-file=dart_define.json',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
