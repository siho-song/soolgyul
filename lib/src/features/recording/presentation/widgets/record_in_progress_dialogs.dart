import 'package:flutter/material.dart';

import '../../../../widgets/app_button.dart';
import '../../../../widgets/app_dialog.dart';

/// Asks, on home, whether to go on with the record the phone kept: true for
/// 이어서 하기, false for 지우기, null when closed with neither.
Future<bool?> askToContinueKeptRecord(BuildContext context) =>
    showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialogBody(
        title: '작성하던 기록이 있어요.\n이어서 할까요?',
        actions: <Widget>[
          AppButton(
            key: const ValueKey<String>('kept-record-forget'),
            label: '지우기',
            variant: AppButtonVariant.neutral,
            size: AppButtonSize.popup,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            key: const ValueKey<String>('kept-record-continue'),
            label: '이어서 하기',
            size: AppButtonSize.popup,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );

/// Asks, as a web card's link arrives over a record or a note being
/// written, whether to see the card first: true for 카드 보기, false for
/// 계속 작성, null when closed with neither.
Future<bool?> askToSeeCardOverRecord(BuildContext context) =>
    showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppDialogBody(
        title: '작성 중인 기록이 있어요.\n카드를 먼저 볼까요?',
        actions: <Widget>[
          AppButton(
            key: const ValueKey<String>('claim-keep-writing'),
            label: '계속 작성',
            variant: AppButtonVariant.neutral,
            size: AppButtonSize.popup,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          AppButton(
            key: const ValueKey<String>('claim-see-card'),
            label: '카드 보기',
            size: AppButtonSize.popup,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
