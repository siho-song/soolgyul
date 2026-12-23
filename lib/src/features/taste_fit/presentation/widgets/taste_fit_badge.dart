import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../data/taste_fit_verdict.dart';

/// Every verdict's headline is written in the app's wine; only a bottle
/// that was not judged is muted.
abstract final class TasteFitColors {
  static Color titleOf(TasteFitBadge badge) => switch (badge) {
    TasteFitBadge.noInfo => AppColors.textSecondary,
    _ => AppColors.actionPrimary,
  };

  /// The pill under the face: its fill and the word's ink — 딱 맞는 in
  /// green, 낯선 in amber, 무난한 in warm grey, 아쉬운 in brick red.
  static (Color, Color) pillOf(TasteFitBadge badge) => switch (badge) {
    TasteFitBadge.star => (AppColors.fitPerfectPill, AppColors.fitPerfectInk),
    TasteFitBadge.unfamiliar => (
      AppColors.fitUnfamiliarPill,
      AppColors.fitUnfamiliarInk,
    ),
    TasteFitBadge.neutral => (
      AppColors.fitNeutralPill,
      AppColors.fitNeutralInk,
    ),
    TasteFitBadge.caution => (
      AppColors.fitDisappointedPill,
      AppColors.fitDisappointedInk,
    ),
    TasteFitBadge.noInfo ||
    TasteFitBadge.unknown => (AppColors.surfaceMuted, AppColors.textTertiary),
  };
}

/// The verdict's face: 결이 smiles for a match, looks plain for plain, is
/// curious for a bottle unlike what the reader liked, and frowns for a
/// caution. A bottle that was not judged shows no face.
class TasteFitBadgeIcon extends StatelessWidget {
  const TasteFitBadgeIcon(this.badge, {this.size = 24, super.key});

  final TasteFitBadge badge;
  final double size;

  static String? assetOf(TasteFitBadge badge) => switch (badge) {
    TasteFitBadge.star => 'assets/icons/fit/perfect.png',
    TasteFitBadge.neutral => 'assets/icons/fit/neutral.png',
    TasteFitBadge.unfamiliar => 'assets/icons/fit/unfamiliar.png',
    TasteFitBadge.caution => 'assets/icons/fit/disappointed.png',
    TasteFitBadge.noInfo || TasteFitBadge.unknown => null,
  };

  @override
  Widget build(BuildContext context) {
    final asset = assetOf(badge);
    if (asset == null) return SizedBox.square(dimension: size);
    return Image.asset(
      asset,
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
  }
}

/// The face at the right of a row with its verdict on a small coloured
/// pill right under it, read aloud by its verdict; `no_info` shows nothing.
class TasteFitRowBadge extends StatelessWidget {
  const TasteFitRowBadge(this.badge, {super.key});

  static String? labelOf(TasteFitBadge badge) => switch (badge) {
    TasteFitBadge.star => '딱 맞는 PICK',
    TasteFitBadge.neutral => '무난한 PICK',
    TasteFitBadge.unfamiliar => '낯선 PICK',
    TasteFitBadge.caution => '아쉬운 PICK',
    TasteFitBadge.noInfo || TasteFitBadge.unknown => null,
  };

  /// The word written on the pill under the face.
  static String? pillLabelOf(TasteFitBadge badge) => switch (badge) {
    TasteFitBadge.star => '딱 맞는',
    TasteFitBadge.neutral => '무난한',
    TasteFitBadge.unfamiliar => '낯선',
    TasteFitBadge.caution => '아쉬운',
    TasteFitBadge.noInfo || TasteFitBadge.unknown => null,
  };

  final TasteFitBadge badge;

  @override
  Widget build(BuildContext context) {
    final label = labelOf(badge);
    final pill = pillLabelOf(badge);
    if (label == null || pill == null) return const SizedBox.shrink();
    final (fill, ink) = TasteFitColors.pillOf(badge);
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TasteFitBadgeIcon(badge, size: AppSizes.fitBadgeFace),
          DecoratedBox(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(AppRadii.chip),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s6,
                vertical: AppSpacing.xxs,
              ),
              child: Text(
                pill,
                maxLines: 1,
                style: AppTextStyles.labelSmall.copyWith(color: ink),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
