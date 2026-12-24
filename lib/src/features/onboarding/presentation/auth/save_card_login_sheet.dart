import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../widgets/app_sheet.dart';
import '../../../auth/data/social_auth_service.dart';
import 'social_login_actions.dart';

/// 카드 저장하기, for a visitor in the app: the card is kept by an account,
/// so the login opens over it. A login that went through moves the app on,
/// and one that goes on in the browser closes the sheet.
Future<void> showSaveCardLoginSheet(
  BuildContext context, {
  required Future<void> Function(SocialAuthProvider provider) onLogin,
}) => showAppSheet<void>(
  context: context,
  builder: (sheet) => AppSheetBody(
    title: '첫 한잔을 축하해요!',
    body: '앱을 지우거나 폰을 바꿔도 사라지지 않게\n계정에 안전하게 보관해 드릴게요',
    children: <Widget>[
      SocialLoginActions(
        onLogin: (provider) async {
          await onLogin(provider);
          if (sheet.mounted) closeLoginSheet(sheet);
        },
      ),
      const SizedBox(height: AppSpacing.sm),
    ],
  ),
);

/// Closes the login [sheet] unless the app has gone on from the page under
/// it, which takes the sheet along.
void closeLoginSheet(BuildContext sheet) {
  if (ModalRoute.of(sheet)?.isCurrent ?? false) Navigator.of(sheet).pop();
}
