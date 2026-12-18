import 'package:flutter/material.dart';

import '../../../../widgets/app_button.dart';
import '../../../../widgets/app_dialog.dart';

/// What the member agrees to: who receives what, for what, and that a no
/// changes nothing in the app.
const adConsentTitle = '광고 성과 측정에 동의할까요? (선택)';
const adConsentBody =
    '동의하면 앱을 연 것과 술 기록을 저장한 것을 이 폰의 광고 식별자와 함께 '
    'Meta에 보내, 어떤 광고를 보고 술결에 왔는지 셉니다.\n\n'
    '· 받는 곳: Meta Platforms, Inc. (미국)\n'
    '· 보내는 것: 앱 실행과 기록 저장 여부, 광고 식별자, 기기 정보(기종·운영체제·언어)\n'
    '· 보내지 않는 것: 기록 내용, 고른 술, 메모, 계정 정보\n\n'
    '동의하지 않아도 모든 기능을 똑같이 쓸 수 있고, '
    '내 정보 → 약관 및 정책에서 언제든 바꿀 수 있어요.';

/// Asks, on Android, whether ads may be measured with this phone: true for
/// 동의, false for 동의 안 함, null when closed with neither (asked again
/// at the next launch). [openPrivacy] opens the privacy policy.
Future<bool?> askAdConsent(
  BuildContext context, {
  required VoidCallback openPrivacy,
}) => showAppDialog<bool>(
  context: context,
  builder: (dialogContext) => AppDialogBody(
    title: adConsentTitle,
    body: adConsentBody,
    below: AppButton(
      key: const ValueKey<String>('ad-consent-privacy'),
      label: '개인정보 처리방침 보기',
      variant: AppButtonVariant.tertiary,
      size: AppButtonSize.compact,
      widthMode: AppButtonWidthMode.intrinsic,
      onPressed: openPrivacy,
    ),
    actions: <Widget>[
      AppButton(
        key: const ValueKey<String>('ad-consent-refuse'),
        label: '동의 안 함',
        variant: AppButtonVariant.neutral,
        size: AppButtonSize.popup,
        onPressed: () => Navigator.of(dialogContext).pop(false),
      ),
      AppButton(
        key: const ValueKey<String>('ad-consent-agree'),
        label: '동의',
        size: AppButtonSize.popup,
        onPressed: () => Navigator.of(dialogContext).pop(true),
      ),
    ],
  ),
);
