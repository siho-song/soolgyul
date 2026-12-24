part of '../taste_card_screen.dart';

// The 술결 카드: the drink on a white card, then 결이's letter under it with
// why it tasted as it did.

/// Only a card read with a valid web ticket is shown before sign-in.
class WebCardPreview extends StatelessWidget {
  const WebCardPreview({required this.card, super.key});

  final TasteCardSnapshotViewData card;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: AppSpacing.lg),
      const Text(
        '내 술결 카드가 도착했어요',
        textAlign: TextAlign.center,
        style: _BiteText.title,
      ),
      const SizedBox(height: AppSpacing.xxl),
      AppSurface(
        variant: AppSurfaceVariant.outlined,
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _DrinkHeader(product: card.product, recordedAt: card.recordedAt),
            const Divider(height: 32, color: _TasteCardColors.ticketLine),
            KeptText(card.bite.nickname, style: _BiteText.title),
            if (card.bite.tags.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final tag in card.bite.tags.take(3))
                    PaperChip(
                      text: '#${tag.label}',
                      icon: tasteCardTagIcons[tag.kind],
                      iconColor: _tagIconColor(tag.kind),
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            _EmphasizedText(
              card.bite.brief ?? card.bite.summary,
              style: _BiteText.body,
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.xxl),
      const Text(
        '로그인하면 전체 분석을 보고\n내 기록에 바로 저장할 수 있어요',
        textAlign: TextAlign.center,
        style: AppTextStyles.body,
      ),
    ],
  );
}

abstract final class _BiteText {
  static const title = AppTextStyle(
    fontSize: 22,
    height: 1.5,
    fontWeight: FontWeight.w600,
    color: _TasteCardColors.wineDeep,
  );
  static const body = AppTextStyle(
    fontSize: 15,
    height: 1.75,
    color: _TasteCardColors.inkSoft,
  );
}

/// The drink, on a card of its own over the letter.
class _DrinkCard extends StatelessWidget {
  const _DrinkCard({
    required this.product,
    required this.recordedAt,
    this.recordPrice,
  });

  final TasteCardProductViewData product;
  final DateTime? recordedAt;
  final RecordPriceEditor? recordPrice;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.surfaceCard,
      borderRadius: BorderRadius.circular(AppRadii.pageCard),
      boxShadow: LetterCard.shadow,
    ),
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: _DrinkHeader(
        product: product,
        recordedAt: recordedAt,
        recordPrice: recordPrice,
        large: true,
      ),
    ),
  );
}

/// 결이's letter: a title with 결이 sitting beside it, then a part for each
/// of [reasons]. A record with no sensation to explain says only that.
class _LetterCard extends StatelessWidget {
  const _LetterCard({required this.reasons});

  final List<_Reasons> reasons;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    alignment: Alignment.topCenter,
    children: <Widget>[
      Container(
        key: const ValueKey<String>('taste-card-letter'),
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xxl,
          AppSpacing.xxl,
          AppSpacing.xxl,
          AppSpacing.xxl,
        ),
        decoration: BoxDecoration(
          color: LetterCard.paper,
          borderRadius: BorderRadius.circular(LetterCard.radius),
          border: Border.all(color: LetterCard.edge),
          boxShadow: LetterCard.shadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _title(),
            for (final (index, part) in reasons.indexed)
              _LetterPart(reasons: part, first: index == 0),
          ],
        ),
      ),
      Positioned(
        top: -LetterCard.tapeOver,
        child: Transform.rotate(
          angle: LetterCard.tapeTilt,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: LetterCard.tape,
              borderRadius: BorderRadius.all(Radius.circular(2)),
            ),
            child: SizedBox.fromSize(size: LetterCard.tapeSize),
          ),
        ),
      ),
    ],
  );

  Widget _title() => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: <Widget>[
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.s10),
          child: reasons.isEmpty
              ? const KeptText('이번 기록에는\n고른 감각이 없어요.', style: LetterCard.body)
              : const KeptText('왜 이런 맛이 났는지\n정리해왔어요', style: LetterCard.title),
        ),
      ),
      const SizedBox(width: AppSpacing.sm),
      Image.asset(
        'assets/mascot/gyeol_sit.webp',
        width: LetterCard.mascotWidth,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
      ),
    ],
  );
}
