import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/device_actions.dart';
import '../utils/app_theme.dart';
import '../widgets/sub_page.dart';

class SafetyScreen extends ConsumerWidget {
  const SafetyScreen({super.key});

  /// South African emergency numbers.
  static const _emergency = [
    ('112', 'Any emergency, from a mobile', Icons.sos_rounded),
    ('10111', 'Police', Icons.local_police_outlined),
    ('10177', 'Ambulance', Icons.medical_services_outlined),
  ];

  static const _tips = [
    (
      Icons.badge_outlined,
      'Check who you\'re meeting',
      'The errand shows your rider\'s name. Ask for it before you hand '
          'anything over.',
    ),
    (
      Icons.payments_outlined,
      'Pay only in the app',
      'A rider should never ask you for cash or a transfer.',
    ),
    (
      Icons.inventory_2_outlined,
      'Pack it properly',
      'Seal your parcel, and never send cash or anything illegal.',
    ),
    (
      Icons.lock_outline_rounded,
      'Keep your code to yourself',
      'Nobody from Erundz or any rider needs your login code.',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SubPage(
      title: 'Safety',
      children: [
        RowGroup(
          rows: [
            for (final (number, who, icon) in _emergency)
              GroupRow(
                key: Key('call-$number'),
                icon: icon,
                title: number,
                subtitle: who,
                trailing: const Icon(Icons.call_rounded),
                onTap: () async {
                  final opened = await ref.read(dialProvider)(number);
                  if (opened || !context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Dial $number from your phone.')),
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: 22),
        const Text(
          'Stay safe',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 12),
        for (final (icon, title, body) in _tips)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                    color: AppColors.text,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        body,
                        style: const TextStyle(
                          color: AppColors.grayText,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
