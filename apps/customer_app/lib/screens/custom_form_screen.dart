import 'package:flutter/material.dart';

import '../models/request_model.dart';
import '../utils/app_theme.dart';
import '../widgets/coming_soon_dialog.dart';

/// MVP placeholder. Phase 2 replaces this with the open-ended request form.
class CustomFormScreen extends StatefulWidget {
  const CustomFormScreen({super.key});

  @override
  State<CustomFormScreen> createState() => _CustomFormScreenState();
}

class _CustomFormScreenState extends State<CustomFormScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showComingSoon(
        context,
        title: 'Custom requests are coming soon',
        message:
            'Soon you\'ll be able to ask for anything that doesn\'t fit '
            'Send, Receive or Shopper.',
      );
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Custom')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(ServiceType.custom.asset, height: 160, cacheWidth: 480),
            const SizedBox(height: 12),
            const Text(
              'Coming soon',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.purple,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
