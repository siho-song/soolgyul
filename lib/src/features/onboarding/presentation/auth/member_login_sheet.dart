import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../widgets/app_sheet.dart';
import '../../../auth/data/social_auth_service.dart';
import 'save_card_login_sheet.dart' show closeLoginSheet;
import 'social_login_actions.dart';

/// 이미 계정이 있어요 on the first page: the login over it. A login that went
/// through moves the app on, and one that goes on in the browser closes the
/// sheet, as the one that keeps a card does.
Future<void> showMemberLoginSheet(
  BuildContext context, {
  required Future<void> Function(SocialAuthProvider provider) onLogin,
}) => showAppSheet<void>(
  context: context,
  builder: (sheet) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      key: const ValueKey<String>('member-login-sheet'),
      padding: appSheetPadding(sheet),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const AppSheetHeading(title: '다시 만나서 반가워요'),
          const SizedBox(height: AppSpacing.xxl),
          SocialLoginActions(
            onLogin: (provider) async {
              await onLogin(provider);
              if (sheet.mounted) closeLoginSheet(sheet);
            },
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    ),
  ),
);
