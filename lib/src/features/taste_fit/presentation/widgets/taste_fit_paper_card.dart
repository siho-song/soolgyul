import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/paper_box.dart';
import '../../data/taste_fit_verdict.dart';
import 'taste_fit_headline.dart';

/// The verdict card on the detail page: a white card edged in a hairline,
/// holding only the verdict's summary flush-left. The verdict pill with
/// 결이 peeking over it hangs on the card's top border at the left, and the
/// card keeps the room above it for them.
class TasteFitPaperCard extends StatelessWidget {
  const TasteFitPaperCard({required this.verdict, super.key});

  final TasteFitVerdict verdict;

  @override
  Widget build(BuildContext context) {
    final wearsPill = TasteFitHeadline.peekAssetOf(verdict.badge) != null;
    final overhang =
        AppSizes.fitVerdictPillLift +
        AppSizes.fitPeekHeight -
        AppSizes.fitPeekPawOverlap;
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.only(top: wearsPill ? overhang : 0),
          child: Container(
            key: const ValueKey<String>('taste-fit-verdict-card'),
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              AppSpacing.s14,
              wearsPill ? AppSizes.fitVerdictCardTop : AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(AppRadii.compactCard),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: verdict.sentence.isEmpty
                ? const SizedBox.shrink()
                : Text(
                    verdict.sentence,
                    style: const AppTextStyle(
                      fontSize: 15,
                      height: 1.75,
                      color: PaperInk.inkSoft,
                    ),
                  ),
          ),
        ),
        if (wearsPill)
          Positioned(
            top: 0,
            left: AppSpacing.s14,
            child: TasteFitHeadline(verdict: verdict),
          ),
      ],
    );
  }
}
