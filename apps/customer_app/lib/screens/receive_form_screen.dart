import 'package:flutter/material.dart';

import '../models/request_model.dart';
import '../widgets/form_page.dart';

class ReceiveFormScreen extends StatelessWidget {
  const ReceiveFormScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const FormPage(
      service: ServiceType.receive,
      title: 'Receive',
      subtitle: 'Get something fetched and brought to you.',
    );
  }
}
