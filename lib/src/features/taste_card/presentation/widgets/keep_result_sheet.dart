import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/start_flow_tokens.dart';
import '../../../../widgets/app_button.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_sheet.dart';
import '../../../../widgets/kept_text.dart';

/// 기록 저장하기 on the web: what the app gives, and the way into it. With
/// [onReopenApp] the visitor was already sent to the store, so the sheet
/// opens the app they may have by now, and the store stays under it.
Future<void> showKeepResultSheet(
  BuildContext context, {
  required VoidCallback onOpenApp,
  VoidCallback? onReopenApp,
  bool closeOnOpen = false,
}) => showAppSheet<void>(
  context: context,
  builder: (sheet) {
    VoidCallback opening(VoidCallback open) => () {
      if (closeOnOpen) Navigator.of(sheet).pop();
      open();
    };
    return _KeepResultSheet(
      onOpenApp: opening(onOpenApp),
      onReopenApp: onReopenApp == null ? null : opening(onReopenApp),
      onClose: () => Navigator.of(sheet).pop(),
    );
  },
);

class _KeepResultSheet extends StatelessWidget {
  const _KeepResultSheet({
    required this.onOpenApp,
    required this.onReopenApp,
    required this.onClose,
  });

  final VoidCallback onOpenApp;
  final VoidCallback? onReopenApp;
  final VoidCallback onClose;

  static const _promises = <String>[
    '방금 본 결과를 앱에서 그대로 이어볼 수 있어요',
    '위스키부터 와인, 사케, 전통주까지 다양한 주종들이 입에 맞을지 확인하실 수 있어요',
    '마신 술이 쌓일수록 내 입맛에 더 정확히 맞춰드릴게요',
    '어려운 술 용어나 맛의 이유도 쉽게 풀어보실 수 있어요',
  ];
  static const _pictureHeight = 84.0;

  @override
  Widget build(BuildContext context) {
    final reopen = onReopenApp;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: appSheetPadding(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Image.asset(
              'assets/mascot/gyeol_note.webp',
              height: _pictureHeight,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
            ),
            const SizedBox(height: AppSpacing.md),
            const AppSheetHeading(title: '방금 남기신 기록\n제가 잘 기억해 뒀어요'),
            const SizedBox(height: AppSpacing.xl),
            for (final promise
                in reopen == null ? _promises : _promises.take(1))
              _Promise(promise),
            const SizedBox(height: AppSpacing.md),
            AppButton(
              key: ValueKey<String>(
                reopen == null ? 'open-app-button' : 'reopen-app-button',
              ),
              label: reopen == null ? '앱에서 이어 보기' : '설치한 앱에서 이어 보기',
              size: AppButtonSize.sheet,
              onPressed: reopen ?? onOpenApp,
            ),
            AppButton(
              key: const ValueKey<String>('keep-result-later'),
              label: reopen == null ? '조금 더 볼게요' : '앱이 아직 없어요',
              variant: AppButtonVariant.tertiary,
              size: AppButtonSize.popup,
              onPressed: reopen == null ? onClose : onOpenApp,
            ),
          ],
        ),
      ),
    );
  }
}

class _Promise extends StatelessWidget {
  const _Promise(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.only(top: AppSpacing.xxs),
          child: AppIcon(
            AppIconAsset.checkMark,
            size: AppSizes.iconMd,
            color: AppColors.actionPrimary,
          ),
        ),
        const SizedBox(width: AppSpacing.s10),
        Expanded(child: KeptText(text, style: StartFlow.promise)),
      ],
    ),
  );
}
