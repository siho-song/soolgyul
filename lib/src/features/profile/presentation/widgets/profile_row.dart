import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_icon.dart';
import '../../../friends/presentation/widgets/social_ui.dart';
import '../../data/profile_edit_words.dart';

/// The top of 내 정보 under its title: the member's face, the nickname, a
/// muted 프로필 편집 and a chevron, with a hairline under it. The whole row
/// opens the profile page.
class ProfileRow extends StatelessWidget {
  const ProfileRow({
    required this.nickname,
    required this.onPressed,
    this.photoUrl,
    super.key,
  });

  final String nickname;
  final String? photoUrl;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Column(
    children: <Widget>[
      InkWell(
        key: const ValueKey<String>('profile-row'),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
          child: Row(
            children: <Widget>[
              SocialAvatar(
                nickname,
                size: AppSizes.profileRowAvatar,
                photoUrl: photoUrl,
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (nickname.isNotEmpty)
                      Text(
                        nickname,
                        key: const ValueKey<String>('profile-nickname'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.profileRowName,
                      ),
                    Text(
                      ProfileEditWords.editRow,
                      style: AppTextStyles.bodyMuted,
                    ),
                  ],
                ),
              ),
              const AppIcon(
                AppIconAsset.next,
                size: AppSizes.iconMd,
                color: AppColors.textTertiary,
              ),
            ],
          ),
        ),
      ),
      const ColoredBox(
        color: AppColors.borderStrong,
        child: SizedBox(height: 1, width: double.infinity),
      ),
    ],
  );
}
