import 'package:flutter/material.dart';

import '../models/request_model.dart';
import '../widgets/form_page.dart';

/// MVP placeholder: collects the request, then shows "Coming soon".
class ShopperFormScreen extends StatelessWidget {
  const ShopperFormScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const FormPage(
      service: ServiceType.shopper,
      title: 'Shopper',
      subtitle: 'Tell us what to buy, where, and your max budget.',
    );
  }
}
