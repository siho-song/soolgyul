import 'package:flutter/material.dart';

import 'app_tokens.dart';
import 'app_typography.dart';

/// Sizes, colours and words' styles of the 술결 카드, a letter from 결이
/// taped under the drink it is about.
abstract final class LetterCard {
  static const paper = Color(0xFFFFFDF7);
  static const edge = Color(0xFFEADFCE);
  static const fold = Color(0xFFDCCBB5);
  static const radius = 10.0;
  static const shadow = <BoxShadow>[
    BoxShadow(color: Color(0x175A3C28), blurRadius: 24, offset: Offset(0, 8)),
  ];

  /// The strip that holds it, half over its top edge.
  static const tape = Color(0xE6E9D9C2);
  static const tapeSize = Size(84, 20);
  static const tapeOver = 9.0;
  static const tapeTilt = -.026;

  static const mascotWidth = 52.0;

  /// The drink's photo beside its name.
  static const photoWidth = 74.0;
  static const photoHeight = 92.0;

  /// The highlighter on an explained word: yellow in what was liked, red in
  /// what was a burden. It covers the lower half of the letters.
  static const liked = Color(0xFFF6DD94);
  static const burden = Color(0xFFF3C4B8);
  static const markFrom = .56;
  static const markTo = .94;

  static const title = AppTextStyle(
    fontSize: 19,
    height: 1.47,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );
  static const label = AppTextStyle(
    fontSize: 13,
    height: 1.54,
    fontWeight: FontWeight.w600,
    color: AppColors.textWarmTertiary,
  );
  static const heading = AppTextStyle(
    fontSize: 18,
    height: 1.44,
    fontWeight: FontWeight.w700,
    color: AppColors.actionPrimary,
  );
  static const body = AppTextStyle(
    fontSize: 15,
    height: 1.67,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );

  /// The dot of a point, and how far its sentences hang from it.
  static const pointIndent = 16.0;
  static const point = AppTextStyle(
    fontSize: 15,
    height: 1.67,
    fontWeight: FontWeight.w400,
    color: AppColors.actionPrimary,
  );
}
