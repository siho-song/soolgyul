import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_icon.dart';
import 'widgets/social_ui.dart';
import '../data/friends_words.dart';

/// What the 친구 part says to a member with no friend yet: what friends
/// give, then the way in. No boxes; the list breathes.
class FriendsOnboarding extends StatelessWidget {
  const FriendsOnboarding({required this.onInvite, super.key});

  final VoidCallback onInvite;

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey<String>('friends-onboarding'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      const SizedBox(height: AppSpacing.lg),
      const Text(FriendsWords.onboardTitle, style: AppTextStyles.socialTitle),
      const SizedBox(height: AppFriendsLayout.onboardingGap),
      const _Benefit(
        icon: AppIconAsset.noteFit,
        title: FriendsWords.onboardFitTitle,
        body: FriendsWords.onboardFitBody,
      ),
      const SizedBox(height: AppSpacing.massive),
      SocialButton(
        key: const ValueKey<String>('friends-empty-invite'),
        label: FriendsWords.emptyInvite,
        onPressed: onInvite,
      ),
    ],
  );
}

class _Benefit extends StatelessWidget {
  const _Benefit({required this.icon, required this.title, required this.body});

  final AppIconAsset icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Row(
        children: <Widget>[
          AppIcon(icon, size: AppSizes.iconLg, color: AppColors.actionPrimary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(title, style: AppTextStyles.cardTitle)),
        ],
      ),
      const SizedBox(height: AppSpacing.xs),
      Text(body, style: AppTextStyles.bodyMuted),
    ],
  );
}
