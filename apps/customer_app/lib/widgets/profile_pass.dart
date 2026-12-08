import 'package:flutter/material.dart';

import '../models/user_model.dart';
import '../providers/profile_stats_provider.dart';
import '../utils/app_theme.dart';
import '../utils/dates.dart';
import '../utils/phone.dart';

/// The customer's "errand pass": who they are, and what's been run for them.
class ProfilePass extends StatelessWidget {
  const ProfilePass({
    super.key,
    required this.user,
    required this.stats,
    required this.onPhoto,
    this.busy = false,
  });

  final UserModel user;
  final ProfileStats stats;
  final VoidCallback onPhoto;

  /// A photo is uploading.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final since = user.createdAt;
    final phone = formatSaMobile(user.phoneNumber);

    return Container(
      key: const Key('profile-pass'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.cardTop, AppColors.cardBottom],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.hasName ? user.fullName : 'Hello there',
                      key: const Key('profile-name'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 23,
                        fontWeight: FontWeight.w900,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(phone, style: const TextStyle(color: Colors.white70)),
                    if (since != null)
                      Text(
                        'With Erundz since ${monthShort(since)} ${since.year}',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              _Photo(user: user, busy: busy, onTap: onPhoto),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: Colors.white12),
          const SizedBox(height: 12),
          Row(
            children: [
              _Stat(
                key: const Key('stat-errands'),
                value: '${stats.errands}',
                label: stats.errands == 1 ? 'errand done' : 'errands done',
              ),
              _Stat(
                key: const Key('stat-km'),
                value: '${stats.km}',
                label: 'km run for you',
              ),
              _Stat(
                key: const Key('stat-riders'),
                value: '${stats.riders}',
                label: stats.riders == 1 ? 'rider met' : 'riders met',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({required this.user, required this.busy, required this.onTap});

  final UserModel user;
  final bool busy;
  final VoidCallback onTap;

  static const size = 72.0;

  @override
  Widget build(BuildContext context) {
    final url = user.profilePictureUrl;
    final placeholder = Center(
      child: user.hasName
          ? Text(
              user.fullName.characters.first.toUpperCase(),
              style: const TextStyle(
                color: AppColors.onLight,
                fontSize: 30,
                fontWeight: FontWeight.w900,
              ),
            )
          : const Icon(
              Icons.person_rounded,
              color: AppColors.onLight,
              size: 38,
            ),
    );

    return Semantics(
      button: true,
      label: url == null ? 'Add a photo' : 'Change your photo',
      child: GestureDetector(
        key: const Key('profile-photo'),
        onTap: busy ? null : onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            children: [
              Container(
                width: size,
                height: size,
                clipBehavior: Clip.antiAlias,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: busy
                    ? const Padding(
                        padding: EdgeInsets.all(24),
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      )
                    : url == null
                    ? placeholder
                    : Image.network(
                        url,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => placeholder,
                      ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AppColors.text,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: const Icon(
                    Icons.photo_camera_rounded,
                    color: Colors.white,
                    size: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({super.key, required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w900,
              height: 1.1,
            ),
          ),
          Text(
            label,
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
