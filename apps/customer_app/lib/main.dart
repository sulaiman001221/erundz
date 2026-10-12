import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'screens/app_shell.dart';
import 'utils/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(AppTheme.overlayStyle);
  runApp(const ProviderScope(child: ErundzApp()));
}

class ErundzApp extends StatelessWidget {
  const ErundzApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Erundz',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.overlayStyle,
        child: child!,
      ),
      home: const AppShell(),
    );
  }
}
