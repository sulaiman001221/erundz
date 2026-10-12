import 'package:flutter/material.dart';

import '../utils/app_theme.dart';

/// Address field. Free text for now; Stage 3 swaps in Google Places.
class LocationInput extends StatelessWidget {
  const LocationInput({
    super.key,
    required this.controller,
    required this.label,
    required this.onChanged,
    this.icon = Icons.location_on_outlined,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final ValueChanged<String> onChanged;
  final FormFieldValidator<String>? validator;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      textInputAction: TextInputAction.next,
      textCapitalization: TextCapitalization.words,
      maxLength: 300,
      buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
      onChanged: onChanged,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: AppColors.text),
      ),
    );
  }
}
