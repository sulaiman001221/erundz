import 'package:flutter/material.dart';

import '../models/request_model.dart';
import '../widgets/form_page.dart';

class SendFormScreen extends StatelessWidget {
  const SendFormScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const FormPage(
      service: ServiceType.send,
      title: 'Send',
      subtitle:
          'Send something across town. Add instructions and we\'ll '
          'follow them.',
    );
  }
}
