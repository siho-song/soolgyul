import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../data/taste_fit_verdict.dart';
import 'taste_fit_badge.dart';

/// The verdict word on a rounded coloured pill, with 결이 peeking over its
/// top edge and both paws on the pill. On the detail page it hangs on the
/// top border of the verdict card; the pill takes the same fill and ink as
/// the badges in the search list.
class TasteFitHeadline extends StatelessWidget {
  const TasteFitHeadline({required this.verdict, super.key});

  final TasteFitVerdict verdict;

  /// The peeking 결이 that holds this verdict's pill; none for a bottle the
  /// server did not judge.
  static String? peekAssetOf(TasteFitBadge badge) => switch (badge) {
    TasteFitBadge.star => 'assets/icons/fit/peek_perfect.png',
    TasteFitBadge.unfamiliar => 'assets/icons/fit/peek_unfamiliar.png',
    TasteFitBadge.neutral => 'assets/icons/fit/peek_neutral.png',
    TasteFitBadge.caution => 'assets/icons/fit/peek_disappointed.png',
    TasteFitBadge.noInfo || TasteFitBadge.unknown => null,
  };

  @override
  Widget build(BuildContext context) {
    final badge = verdict.badge;
    final peek = peekAssetOf(badge);
    if (peek == null) return const SizedBox.shrink();
    final (fill, ink) = TasteFitColors.pillOf(badge);
    return Semantics(
      label: verdict.headline,
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          // The pill is drawn below the room kept for the paws, so the paws
          // rest on its top edge.
          Padding(
            padding: const EdgeInsets.only(
              top: AppSizes.fitPeekHeight - AppSizes.fitPeekPawOverlap,
            ),
            child: DecoratedBox(
              key: const ValueKey<String>('taste-fit-verdict-pill'),
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(AppRadii.chip),
                border: Border.all(color: ink.withValues(alpha: .18)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                child: Text(
                  verdict.headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.sectionTitleSm.copyWith(
                    color: ink,
                    height: 1.2,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: AppSpacing.lg,
            child: SizedBox(
              width: AppSizes.fitPeekWidth,
              height: AppSizes.fitPeekHeight,
              child: Image.asset(
                peek,
                fit: BoxFit.contain,
                alignment: Alignment.bottomCenter,
                filterQuality: FilterQuality.medium,
                excludeFromSemantics: true,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
