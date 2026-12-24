import 'app_tokens.dart';
import 'app_typography.dart';
import 'package:flutter/material.dart';

/// Sizes, colours and words' styles of 매거진, 친구 추가, 친구 관리 and 알림.
abstract final class SocialLayout {
  /// The room these pages keep at their sides.
  static const pageX = AppSpacing.lg;

  /// Over 결이's face where a list has nothing to show.
  static const emptyTop = 70.0;
  static const emptyFace = 72.0;

  /// A person's row, and the small pill at its end.
  static const rowHeight = 56.0;
  static const pillHeight = 36.0;
  static const moreIcon = 22.0;

  /// A page's or a sheet's one wide button.
  static const wideButton = 54.0;
  static const wideButtonRadius = 18.0;

  /// The trash behind a notice slid to the left.
  static const swipeButton = 76.0;
  static const swipeIcon = 22.0;

  /// The mark on a cover with more pictures behind it.
  static const galleryMark = 18.0;

  /// The colours of a card to send: a dot, the ring around the chosen one
  /// and the room each takes a tap in.
  static const toneDot = 22.0;
  static const toneRing = 32.0;
  static const toneRingEdge = 2.0;
  static const toneCell = 38.0;
}

abstract final class SocialColors {
  static const pillSand = Color(0xFFF1E8DC);
  static const swipeDelete = Color(0xFFC4513F);
  static const galleryCounter = Color(0x8C1E1A18);
}

abstract final class SocialText {
  static const personName = AppTextStyle(
    fontSize: 15,
    height: 1.4,
    fontWeight: FontWeight.w600,
  );
  static const initial = AppTextStyle(
    fontSize: 14,
    height: 1.4,
    fontWeight: FontWeight.w700,
    color: AppColors.actionPrimaryStrong,
  );
  static const standing = AppTextStyle(
    fontSize: 14,
    height: 1.4,
    fontWeight: FontWeight.w600,
    color: AppColors.textWarmTertiary,
  );
  static const pill = AppTextStyle(
    fontSize: 13,
    height: 1.2,
    fontWeight: FontWeight.w700,
  );
  static const pillTall = AppTextStyle(
    fontSize: 14,
    height: 1.2,
    fontWeight: FontWeight.w700,
  );
  static const empty = AppTextStyle(
    fontSize: 16,
    height: 25 / 16,
    fontWeight: FontWeight.w600,
  );
  static const searched = AppTextStyle(
    fontSize: 16,
    height: 1.4,
    fontWeight: FontWeight.w600,
  );
  static const searchHint = AppTextStyle(
    fontSize: 15,
    height: 1.4,
    fontWeight: FontWeight.w500,
    color: AppColors.textWarmTertiary,
  );
  static const noticeTime = AppTextStyle(
    fontSize: 13,
    height: 19 / 13,
    fontWeight: FontWeight.w500,
    color: AppColors.textWarmTertiary,
  );
  static const articleBody = AppTextStyle(
    fontSize: 15,
    height: 26 / 15,
    fontWeight: FontWeight.w500,
  );
  static const articleTags = AppTextStyle(
    fontSize: 14,
    height: 1.5,
    fontWeight: FontWeight.w700,
    color: AppColors.actionPrimary,
  );
}
