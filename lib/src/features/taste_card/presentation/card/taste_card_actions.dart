part of '../taste_card_screen.dart';

// 앱에서 로그인 전에 만든 첫 카드의 제목과 하단 고정 저장 버튼입니다.

class _FirstCardTitle extends StatelessWidget {
  const _FirstCardTitle();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.fromLTRB(
      AppSpacing.screenX,
      AppSpacing.lg,
      AppSpacing.screenX,
      AppSpacing.sm,
    ),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text('첫 한잔 카드가 도착했어요', style: StartFlow.cardHeadline),
    ),
  );
}

class _SaveCardBar extends StatelessWidget {
  const _SaveCardBar({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.socialX,
      AppSpacing.md,
      AppSpacing.socialX,
      AppSpacing.xl,
    ),
    child: AppButton(
      key: const ValueKey<String>('save-first-card'),
      label: '카드 저장하기',
      size: AppButtonSize.sheet,
      onPressed: onPressed,
    ),
  );
}
