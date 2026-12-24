import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_sheet.dart';
import '../../../widgets/kept_text.dart';

/// Asks the member whether the app may send its notifications, before the
/// phone asks. `true` when the member wants them; anything else is "not
/// now".
Future<bool?> showNotificationPromptSheet(BuildContext context) =>
    showAppSheet<bool>(
      context: context,
      builder: (_) => const NotificationPromptSheet(),
    );

/// What the sheet says under its question, and what taking the notices
/// agrees to, under the buttons.
const notificationPromptNote = '새로운 술 이야기와 혜택을 가장 먼저 받아 보세요.';
const notificationPromptConsent = '알림을 받으면\n광고성 정보(혜택·추천) 수신에 동의하게 돼요.';

class NotificationPromptSheet extends StatelessWidget {
  const NotificationPromptSheet({super.key});

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: appSheetPadding(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const AppSheetHeading(
            title: '새 소식과 혜택을 알려 드릴까요?',
            description: notificationPromptNote,
          ),
          const SizedBox(height: AppSpacing.xxl),
          AppButton(
            key: const ValueKey<String>('notification-prompt-accept'),
            label: '알림 받기',
            size: AppButtonSize.sheet,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: AppSpacing.xs),
          AppButton(
            key: const ValueKey<String>('notification-prompt-later'),
            label: '다음에 할게요',
            variant: AppButtonVariant.tertiary,
            size: AppButtonSize.popup,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          const SizedBox(height: AppSpacing.xs),
          const KeptText(
            notificationPromptConsent,
            textAlign: TextAlign.center,
            style: AppTextStyles.caption,
          ),
        ],
      ),
    ),
  );
}
