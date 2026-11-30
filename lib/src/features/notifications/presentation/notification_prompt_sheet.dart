import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_sheet.dart';

/// Asks the member whether the app may send its notifications, before the
/// phone asks. `true` when the member wants them; anything else is "not
/// now".
Future<bool?> showNotificationPromptSheet(BuildContext context) =>
    showAppSheet<bool>(
      context: context,
      builder: (_) => const NotificationPromptSheet(),
    );

/// What the sheet says under its question, as a list.
const notificationPromptPoints = <String>[
  '취향 추천과 새로운 술 이야기를 가장 먼저 받아보세요.',
  '알림을 받으면 광고성 정보(혜택·추천) 수신에 동의하게 돼요.',
];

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
          const Text(
            '내 입에 딱 맞는 술,\n놓치지 않게 알려드릴까요?',
            style: AppTextStyles.sheetTitle,
          ),
          const SizedBox(height: AppSpacing.md),
          // What turning them on means, one point a line.
          for (final (index, point)
              in notificationPromptPoints.indexed) ...<Widget>[
            if (index > 0) const SizedBox(height: AppSpacing.xs),
            _Point(point),
          ],
          const SizedBox(height: AppSpacing.xxl),
          AppButton(
            key: const ValueKey<String>('notification-prompt-accept'),
            label: '맞춤 알림 받기',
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
        ],
      ),
    ),
  );
}

/// One line of the list: a small dot, then the words, which wrap under
/// themselves and not under the dot.
class _Point extends StatelessWidget {
  const _Point(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      const Text('•  ', style: AppTextStyles.sheetBody),
      Expanded(child: Text(text, style: AppTextStyles.sheetBody)),
    ],
  );
}
