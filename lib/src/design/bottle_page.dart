import 'package:flutter/material.dart';

import 'app_tokens.dart';
import 'app_typography.dart';
import 'start_flow_tokens.dart';

/// Sizes and words' styles of a bottle's own page.
abstract final class BottlePage {
  static const photoGround = StartFlow.photoGround;
  static const photoWidth = 112.0;
  static const photoHeight = 140.0;

  /// The mark after a name cut short.
  static const unfold = 20.0;

  /// 기록하기 and the save button beside it.
  static const button = 54.0;
  static const recordWidth = 124.0;

  static const gaugeLine = 30.0;

  static const name = AppTextStyle(
    fontSize: 21,
    height: 28 / 21,
    fontWeight: FontWeight.w800,
    letterSpacing: -.6,
    color: AppColors.textPrimary,
  );

  /// A name that does not fit two lines of [name].
  static const longName = AppTextStyle(
    fontSize: 18,
    height: 25 / 18,
    fontWeight: FontWeight.w800,
    letterSpacing: -.5,
    color: AppColors.textPrimary,
  );
  static const nameEn = AppTextStyle(
    fontSize: 13,
    height: 18 / 13,
    color: AppColors.textSecondary,
  );
  static const kind = AppTextStyle(
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );
  static const strength = AppTextStyle(
    fontSize: 12,
    height: 1.2,
    fontWeight: FontWeight.w500,
    letterSpacing: 1.4,
    color: AppColors.textSecondary,
  );
}
