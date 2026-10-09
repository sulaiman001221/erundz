import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'screens/app_shell.dart';
import 'utils/app_theme.dart';

void main() {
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
      home: const AppShell(),
    );
  }
}
