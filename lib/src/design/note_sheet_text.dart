import 'package:flutter/material.dart';

import 'app_tokens.dart';
import 'app_typography.dart';

/// What the 테이스팅 노트 is written in.
abstract final class NoteSheetText {
  /// 술결 카드 | 테이스팅 노트, the one chosen.
  static const tab = AppTextStyle(
    fontSize: 18,
    height: 1.4,
    fontWeight: FontWeight.w700,
    letterSpacing: -.36,
  );

  /// The bottle's name on its card.
  static const bottle = AppTextStyle(
    fontSize: 18,
    height: 25 / 18,
    fontWeight: FontWeight.w700,
    letterSpacing: -.18,
  );

  /// What is not written, and the tab not chosen.
  static const quiet = Color(0xFF8A7D73);

  /// The small name of a fact, and its value.
  static const factName = AppTextStyle(
    fontSize: 12,
    height: 1.6,
    fontWeight: FontWeight.w500,
    color: AppColors.textTertiary,
  );
  static const factValue = AppTextStyle(
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w600,
  );

  /// How many more a folded fact holds.
  static const more = AppTextStyle(
    fontSize: 12,
    height: 1.5,
    fontWeight: FontWeight.w700,
    color: AppColors.actionPrimary,
  );

  /// 총평, and the lines under it.
  static const overall = AppTextStyle(
    fontSize: 17,
    height: 28 / 17,
    fontWeight: FontWeight.w500,
    letterSpacing: -.17,
  );
  static const line = AppTextStyle(
    fontSize: 15,
    height: 22 / 15,
    fontWeight: FontWeight.w500,
  );

  static const blankName = AppTextStyle(
    fontSize: 14,
    height: 22 / 14,
    fontWeight: FontWeight.w500,
    color: AppColors.textWarmTertiary,
  );
  static const blankMark = AppTextStyle(
    fontSize: 15,
    height: 22 / 15,
    fontWeight: FontWeight.w600,
    color: quiet,
  );

  /// The band at the foot of what was written.
  static const price = AppTextStyle(
    fontSize: 17,
    height: 24 / 17,
    fontWeight: FontWeight.w700,
  );
  static const revisit = AppTextStyle(
    fontSize: 13,
    height: 24 / 13,
    fontWeight: FontWeight.w700,
    color: AppColors.actionPrimary,
  );
  static const bought = AppTextStyle(
    fontSize: 13,
    height: 19 / 13,
    fontWeight: FontWeight.w500,
    color: AppColors.textTertiary,
  );

  /// 상세 기록: a part's name, the look's option, an aroma, a gauge's name.
  static const sense = AppTextStyle(
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w700,
  );
  static const lookValue = AppTextStyle(
    fontSize: 14,
    height: 19 / 14,
    fontWeight: FontWeight.w700,
  );
  static const aroma = AppTextStyle(
    fontSize: 14,
    height: 24 / 14,
    fontWeight: FontWeight.w600,
  );
  static const gauge = AppTextStyle(
    fontSize: 13,
    height: 1.4,
    fontWeight: FontWeight.w600,
  );
  static const gaugeEnd = AppTextStyle(
    fontSize: 12,
    height: 1.35,
    fontWeight: FontWeight.w500,
    color: AppColors.textTertiary,
  );
}
