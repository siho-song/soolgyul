import '../../../../design/app_tokens.dart';
import 'package:flutter/material.dart';

import '../../../../design/app_typography.dart';
import '../../../../widgets/app_surface.dart';
import '../../../../widgets/paper_box.dart';
import '../../data/taste_fit_verdict.dart';

/// The verdict on the page: the one short sentence, then the hashtag
/// chips that carry the specifics, in the same ink as the 술결카드. The headline sits by the product name,
/// above the card.
class TasteFitPaperCard extends StatelessWidget {
  const TasteFitPaperCard({required this.verdict, super.key});

  final TasteFitVerdict verdict;

  @override
  Widget build(BuildContext context) {
    return AppSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (verdict.sentence.isNotEmpty)
            Text(
              verdict.sentence,
              style: const AppTextStyle(
                fontSize: 15,
                height: 1.75,
                color: PaperInk.inkSoft,
              ),
            ),
          if (verdict.tags.isNotEmpty) ...<Widget>[
            if (verdict.sentence.isNotEmpty)
              const SizedBox(height: AppSpacing.s14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                // In the brand's walnut on a deeper fill than the card's
                // chips, so the specifics read at a glance.
                for (final tag in verdict.tags)
                  PaperChip(
                    text: tag,
                    background: AppColors.surfaceMuted,
                    textColor: AppColors.actionPrimary,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
