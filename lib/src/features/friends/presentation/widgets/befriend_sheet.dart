import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../widgets/app_button.dart';
import 'social_ui.dart' show SocialButton, SocialTone;
import '../../../../widgets/app_sheet.dart';
import '../../data/friends_words.dart';

/// Home's offer after a shared bottle was seen: befriend its sender. Gives
/// true when 친구 맺기 was chosen; null when it was closed or dragged down.
Future<bool?> showBefriendSheet(BuildContext context, {required String name}) =>
    showAppSheet<bool>(
      context: context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          key: const ValueKey<String>('befriend-sheet'),
          padding: appSheetPadding(sheetContext),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AppSheetHeading(
                title: FriendsWords.befriendTitle(name),
                description: FriendsWords.befriendBody,
              ),
              // The 공개 범위 sheet's sand button.
              const SizedBox(height: AppSpacing.xxl),
              SocialButton(
                key: const ValueKey<String>('befriend-confirm'),
                label: FriendsWords.befriend,
                tone: SocialTone.sand,
                onPressed: () => Navigator.of(sheetContext).pop(true),
              ),
              const SizedBox(height: AppSpacing.sm),
              AppButton(
                key: const ValueKey<String>('befriend-close'),
                label: FriendsWords.befriendClose,
                variant: AppButtonVariant.tertiary,
                size: AppButtonSize.popup,
                onPressed: () => Navigator.of(sheetContext).pop(),
              ),
            ],
          ),
        ),
      ),
    );
