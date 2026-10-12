import 'package:flutter/material.dart';

import '../utils/app_theme.dart';
import '../utils/constants.dart';

class BudgetSlider extends StatelessWidget {
  const BudgetSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = 'Budget',
  });

  final int value;
  final ValueChanged<int> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.gray,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                'R$value',
                style: const TextStyle(
                  color: AppColors.text,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          Slider(
            value: value.toDouble(),
            min: AppConstants.budgetMin.toDouble(),
            max: AppConstants.budgetMax.toDouble(),
            divisions: (AppConstants.budgetMax - AppConstants.budgetMin) ~/ 5,
            label: 'R$value',
            onChanged: (v) => onChanged(v.round()),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final preset in AppConstants.budgetPresets)
                ChoiceChip(
                  label: Text('R$preset'),
                  selected: value == preset,
                  showCheckmark: false,
                  selectedColor: AppColors.text,
                  backgroundColor: AppColors.surfaceHigh,
                  side: BorderSide.none,
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: value == preset ? Colors.white : AppColors.text,
                  ),
                  onSelected: (_) => onChanged(preset),
                ),
            ],
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}
