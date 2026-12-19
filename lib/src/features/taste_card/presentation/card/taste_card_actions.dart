part of '../taste_card_screen.dart';

// 웹의 하단 고정 앱 안내 바입니다.

/// The web's one action under the card, fixed at the bottom while the card
/// scrolls. Before a price band is picked it opens the band's sheet; then,
/// or without bands, it opens the app, with the line under it saying the
/// card just made carries on there.
class _OpenAppBar extends StatelessWidget {
  const _OpenAppBar({
    required this.onPressed,
    this.label = '이 입맛으로 1등 술 보러 가기',
    this.opensApp = true,
  });

  final VoidCallback onPressed;
  final String label;

  /// Whether it opens the app, which the line under it speaks of; false
  /// for the band's sheet.
  final bool opensApp;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    // On the page's 한지 like the card above it, under one thin line.
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: _TasteCardColors.ticketLine)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 14, 28, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 58,
              width: double.infinity,
              child: AppButton(
                key: ValueKey<String>(
                  opensApp ? 'open-app-button' : 'pick-band-button',
                ),
                label: label,
                onPressed: onPressed,
                variant: AppButtonVariant.accent,
                size: AppButtonSize.prominent,
              ),
            ),
            if (opensApp) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Text(
                '방금 만든 카드는 앱에 자동으로 옮겨져요',
                textAlign: TextAlign.center,
                style: AppTextStyles.labelSmall.copyWith(
                  fontWeight: FontWeight.w400,
                  color: _TasteCardColors.inkSoft,
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// On the web, under the card (not under the tasting note), when no price
/// band can be picked: a peek at the 내게 맞는 술 찾기 list the app keeps
/// for this taste, ranks 1 to 3 with the drinks blurred, so the visitor
/// sees there is a 1등 before opening the app. Touching it opens the app
/// like the bar below.
class _TopDrinkTeaser extends StatelessWidget {
  const _TopDrinkTeaser({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.xxl,
      AppSpacing.xl,
      AppSpacing.xxl,
      AppSpacing.md,
    ),
    child: Semantics(
      button: true,
      label: '내게 맞는 술 찾기, 이 입맛 기준 1위부터 3위, 앱에서 보기',
      excludeSemantics: true,
      child: GestureDetector(
        key: const ValueKey<String>('top-drink-teaser'),
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('내게 맞는 술 찾기', style: _TasteCardText.cardTitle),
            SizedBox(height: AppSpacing.xxs),
            Text(
              '방금 분석한 입맛 기준으로 마트·편의점 1등 술이 준비돼 있어요',
              style: _TasteCardText.cardBody,
            ),
            SizedBox(height: AppSpacing.md),
            _RankingBox(child: _BlurredRows()),
          ],
        ),
      ),
    ),
  );
}
