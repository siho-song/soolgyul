import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/start_flow_tokens.dart';
import '../../../../widgets/app_button.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_sheet.dart';
import '../../../../widgets/kept_text.dart';

/// Opening the app from a web result: what the app gives, and the way into it. With
/// [onReopenApp] the visitor was already sent to the store, so the sheet
/// opens the app they may have by now, and the store stays under it.
Future<void> showKeepResultSheet(
  BuildContext context, {
  required VoidCallback onOpenApp,
  VoidCallback? onReopenApp,
  bool closeOnOpen = false,
  bool repeat = false,
}) => showAppSheet<void>(
  context: context,
  builder: (sheet) {
    VoidCallback opening(VoidCallback open) => () {
      if (closeOnOpen) Navigator.of(sheet).pop();
      open();
    };
    if (repeat && onReopenApp == null) {
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: appSheetPadding(sheet),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Image.asset(
                'assets/mascot/gyeol_glass.webp',
                height: 92,
                filterQuality: FilterQuality.medium,
                excludeFromSemantics: true,
              ),
              const SizedBox(height: AppSpacing.lg),
              const AppSheetHeading(
                title: '다른 술도 궁금하신가요?',
                description: '술결 앱에서는 궁금한 술을 언제든 검색하고\n내 입맛에 맞을지 확인할 수 있어요.',
              ),
              const SizedBox(height: AppSpacing.socialSection),
              AppButton(
                label: '앱에서 확인하기',
                size: AppButtonSize.sheet,
                onPressed: opening(onOpenApp),
              ),
              AppButton(
                label: '조금 더 볼게요',
                variant: AppButtonVariant.tertiary,
                size: AppButtonSize.popup,
                onPressed: () => Navigator.pop(sheet),
              ),
            ],
          ),
        ),
      );
    }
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

  static const _promises = [
    (AppIconAsset.camera, '사진만 찍어도 내 입맛에 맞는지'),
    (AppIconAsset.search, '궁금한 술은 언제든 검색하고'),
    (AppIconAsset.memo, '마신 술을 기록할수록 더 정확하게'),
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
            AppSheetHeading(
              title: reopen == null
                  ? '이제 술 고를 때마다\n결이에게 물어보세요!'
                  : '방금 남기신 기록\n제가 잘 기억해 뒀어요',
            ),
            const SizedBox(height: AppSpacing.xl),
            if (reopen == null)
              for (final (icon, promise) in _promises) _Promise(icon, promise)
            else
              const _Promise(
                AppIconAsset.checkMark,
                '방금 본 결과를 앱에서 그대로 이어볼 수 있어요',
              ),
            const SizedBox(height: AppSpacing.md),
            AppButton(
              key: ValueKey<String>(
                reopen == null ? 'open-app-button' : 'reopen-app-button',
              ),
              label: reopen == null ? '술결 앱에서 계속하기' : '설치한 앱에서 이어 보기',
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
  const _Promise(this.icon, this.text);
  final AppIconAsset icon;

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xxs),
          child: AppIcon(
            icon,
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
