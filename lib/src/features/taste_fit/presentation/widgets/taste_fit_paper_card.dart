import 'package:flutter/material.dart';

import '../../../../design/app_typography.dart';
import '../../../../widgets/app_surface.dart';
import '../../../../widgets/paper_box.dart';
import '../../data/taste_fit_verdict.dart';

/// The verdict on the page: its one short sentence, in the same ink as the
/// 한잔 카드, and no hashtags. The headline sits by the product name, above
/// the card.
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
        ],
      ),
    );
  }
}
