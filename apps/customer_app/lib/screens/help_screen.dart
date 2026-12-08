import 'package:flutter/material.dart';

import '../utils/app_theme.dart';
import '../widgets/sub_page.dart';

/// Answers to how the app behaves today. Change them when the behaviour does.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  static const _answers = [
    (
      'How is the price worked out?',
      'From the road distance between your pickup and delivery addresses. '
          'Special instructions add a small fee. You always see the price '
          'before you pay.',
    ),
    (
      'Can I cancel an errand?',
      'Yes, until a rider accepts it. Open Activity and tap Cancel on the '
          'errand.',
    ),
    (
      'What happens to my money if I cancel?',
      'If you had already paid, the errand shows Refund due and the money is '
          'sent back to the card you paid with.',
    ),
    (
      'How does Rebook work?',
      'It copies the places and item from a past errand, at today\'s price. '
          'We ask the rider from last time first; if they are busy, another '
          'rider takes it.',
    ),
    (
      'How do I follow my delivery?',
      'Open the errand from Activity. Once a rider is on it you can watch them '
          'on the map, with an approximate arrival time.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return SubPage(
      title: 'Help',
      children: [
        RowGroup(
          rows: [
            for (final (question, answer) in _answers)
              Theme(
                // No extra lines around the open question.
                data: Theme.of(
                  context,
                ).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  iconColor: AppColors.text,
                  textColor: AppColors.text,
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  title: Text(
                    question,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  children: [
                    Text(answer, style: const TextStyle(height: 1.45)),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
