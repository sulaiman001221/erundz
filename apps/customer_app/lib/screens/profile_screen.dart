import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/device_actions.dart';
import '../models/saved_place.dart';
import '../models/user_model.dart';
import '../providers/auth_provider.dart';
import '../providers/profile_stats_provider.dart';
import '../providers/saved_places_provider.dart';
import '../providers/service_provider.dart';
import '../providers/user_provider.dart';
import '../utils/app_theme.dart';
import '../utils/money.dart';
import '../widgets/profile_pass.dart';
import '../widgets/setup_card.dart';
import '../widgets/sub_page.dart';
import 'edit_profile_screen.dart';
import 'help_screen.dart';
import 'payment_history_screen.dart';
import 'safety_screen.dart';
import 'saved_places_screen.dart';

enum _PhotoChoice { camera, gallery, remove }

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _uploading = false;

  void _open(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  Future<void> _changePhoto(UserModel user) async {
    final choice = await showModalBottomSheet<_PhotoChoice>(
      context: context,
      backgroundColor: AppColors.surface,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GroupRow(
                icon: Icons.photo_camera_outlined,
                title: 'Take a photo',
                onTap: () => Navigator.pop(context, _PhotoChoice.camera),
              ),
              GroupRow(
                icon: Icons.photo_library_outlined,
                title: 'Choose from gallery',
                onTap: () => Navigator.pop(context, _PhotoChoice.gallery),
              ),
              if (user.profilePictureUrl != null)
                GroupRow(
                  icon: Icons.delete_outline_rounded,
                  title: 'Remove photo',
                  color: AppColors.red,
                  onTap: () => Navigator.pop(context, _PhotoChoice.remove),
                ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;

    try {
      final file = choice == _PhotoChoice.remove
          ? null
          : await ref.read(photoPickProvider)(
              camera: choice == _PhotoChoice.camera,
            );
      // Backed out of the camera or gallery.
      if (file == null && choice != _PhotoChoice.remove) return;
      if (!mounted) return;
      setState(() => _uploading = true);
      await ref.read(userProvider.notifier).setPhoto(await file?.readAsBytes());
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("We couldn't update your photo.")),
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You\'ll need a new code to sign back in.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Stay'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    ref.read(navIndexProvider.notifier).select(0);
    await ref.read(authProvider).signOut();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userProvider);

    return SafeArea(
      bottom: false,
      child: user.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(userProvider),
            child: const Text('We couldn\'t load your profile. Try again'),
          ),
        ),
        data: (u) => u == null ? const SizedBox.shrink() : _page(u),
      ),
    );
  }

  Widget _page(UserModel user) {
    final stats = ref.watch(profileStatsProvider);
    final places = ref.watch(savedPlacesProvider).value;
    final hasHome = places?.any((p) => p.label == SavedPlace.home) ?? false;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        const Text(
          'Profile',
          style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 12),
        ProfilePass(
          user: user,
          stats: stats,
          busy: _uploading,
          onPhoto: () => _changePhoto(user),
        ),
        const SizedBox(height: 12),
        // Waits for the saved places, so the count doesn't jump.
        if (places != null)
          SetupCard(
            steps: [
              (
                title: 'Add your name',
                done: user.hasName,
                onTap: () => _open(const EditProfileScreen()),
              ),
              (
                title: 'Add your email',
                done: user.email != null && user.email!.isNotEmpty,
                onTap: () => _open(const EditProfileScreen()),
              ),
              (
                title: 'Add a photo',
                done: user.profilePictureUrl != null,
                onTap: () => _changePhoto(user),
              ),
              (
                title: 'Save your home address',
                done: hasHome,
                onTap: () =>
                    _open(const AddPlaceScreen(label: SavedPlace.home)),
              ),
            ],
          ),
        _TileRow(
          left: _Tile(
            key: const Key('tile-places'),
            icon: Icons.bookmark_outline_rounded,
            title: 'Saved places',
            line: switch (places?.length ?? 0) {
              0 => 'Home, work, more',
              1 => '1 place saved',
              final n => '$n places saved',
            },
            onTap: () => _open(const SavedPlacesScreen()),
          ),
          right: _Tile(
            key: const Key('tile-payments'),
            icon: Icons.account_balance_wallet_outlined,
            title: 'Payments',
            line: stats.paidCents == 0
                ? 'Nothing paid yet'
                : '${formatRand(stats.paidCents)} paid',
            onTap: () => _open(const PaymentHistoryScreen()),
          ),
        ),
        const SizedBox(height: 10),
        _TileRow(
          left: _Tile(
            key: const Key('tile-help'),
            icon: Icons.help_outline_rounded,
            title: 'Help',
            line: 'Prices and refunds',
            onTap: () => _open(const HelpScreen()),
          ),
          right: _Tile(
            key: const Key('tile-safety'),
            icon: Icons.shield_outlined,
            title: 'Safety',
            line: 'Emergency numbers',
            onTap: () => _open(const SafetyScreen()),
          ),
        ),
        const SizedBox(height: 12),
        RowGroup(
          rows: [
            GroupRow(
              key: const Key('personal-details'),
              icon: Icons.person_outline_rounded,
              title: 'Personal details',
              subtitle: user.email == null || user.email!.isEmpty
                  ? 'Name and email'
                  : user.email,
              onTap: () => _open(const EditProfileScreen()),
            ),
            GroupRow(
              key: const Key('log-out'),
              icon: Icons.logout_rounded,
              title: 'Log out',
              color: AppColors.red,
              trailing: const SizedBox.shrink(),
              onTap: _logout,
            ),
          ],
        ),
      ],
    );
  }
}

class _TileRow extends StatelessWidget {
  const _TileRow({required this.left, required this.right});

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: left),
        const SizedBox(width: 10),
        Expanded(child: right),
      ],
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.icon,
    required this.title,
    required this.line,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // The same lopsided corners as the activity thumbnails.
    const corners = BorderRadius.only(
      topLeft: Radius.circular(28),
      topRight: Radius.circular(14),
      bottomRight: Radius.circular(28),
      bottomLeft: Radius.circular(14),
    );
    return Material(
      color: AppColors.surface,
      borderRadius: corners,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(
                  color: AppColors.text,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: Colors.white, size: 19),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                line,
                style: const TextStyle(
                  color: AppColors.grayText,
                  fontSize: 12.5,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
