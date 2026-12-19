part of '../taste_card_screen.dart';

// 웹의 하단 고정 앱 안내 바입니다.

/// The web's one action under the card, fixed at the bottom while the card
/// scrolls: it promises the visitor's best-fitting drink, and the line
/// under it says the card just made carries on in the app.
class _OpenAppBar extends StatelessWidget {
  const _OpenAppBar({required this.onPressed});

  final VoidCallback onPressed;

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
                key: const ValueKey<String>('open-app-button'),
                label: '이 입맛으로 1등 술 보러 가기',
                onPressed: onPressed,
                variant: AppButtonVariant.accent,
                size: AppButtonSize.prominent,
              ),
            ),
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
        ),
      ),
    ),
  );
}

/// On the web, under the card (not under the tasting note): a peek at the
/// 내게 맞는 술 찾기 list the app keeps for this taste, ranks 1 to 3 with
/// the drinks blurred, so the visitor sees there is a 1등 before opening
/// the app. Touching it opens the app like the bar below.
class _TopDrinkTeaser extends StatelessWidget {
  const _TopDrinkTeaser({required this.onPressed});

  final VoidCallback onPressed;

  // Stand-ins drawn only under the blur; no real drink is named.
  static const _rows = <(String, String)>[
    ('1위', '입맛에 꼭 맞는 술'),
    ('2위', '그다음 잘 맞는 술'),
    ('3위', '함께 보면 좋은 술'),
  ];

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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text('내게 맞는 술 찾기', style: _TasteCardText.cardTitle),
            const SizedBox(height: AppSpacing.xxs),
            const Text(
              '방금 분석한 입맛 기준으로 마트·편의점 1등 술이 준비돼 있어요',
              style: _TasteCardText.cardBody,
            ),
            const SizedBox(height: AppSpacing.md),
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(AppRadii.compactCard),
                border: Border.all(color: _TasteCardColors.ticketLine),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.sm,
                ),
                child: Column(
                  children: <Widget>[
                    for (final (rank, name) in _rows) _row(rank, name),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _row(String rank, String name) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    child: Row(
      children: <Widget>[
        SizedBox(
          width: AppSizes.iconXxl,
          child: Text(rank, style: _TasteCardText.cardTitle),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
            child: Row(
              children: <Widget>[
                const AppIcon(
                  AppIconAsset.wine,
                  size: AppSizes.iconMd,
                  color: _TasteCardColors.wineDeep,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(name, style: _TasteCardText.cardBody)),
                const Text('98%', style: _TasteCardText.cardTitle),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
