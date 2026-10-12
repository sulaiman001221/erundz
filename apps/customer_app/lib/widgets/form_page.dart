import 'package:flutter/material.dart';

import '../models/request_model.dart';
import '../utils/app_theme.dart';
import 'errand_form.dart';

/// Scaffold + header shared by the Send, Receive and Shopper screens.
class FormPage extends StatelessWidget {
  const FormPage({
    super.key,
    required this.service,
    required this.title,
    required this.subtitle,
  });

  final ServiceType service;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: const LinearGradient(
                  colors: [AppColors.cardTop, AppColors.cardBottom],
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      subtitle,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                  ),
                  Image.asset(
                    service.asset,
                    height: 76,
                    width: 76,
                    fit: BoxFit.contain,
                    cacheWidth: 240,
                  ),
                ],
              ),
            ),
          ),
          Expanded(child: ErrandForm(service: service)),
        ],
      ),
    );
  }
}
