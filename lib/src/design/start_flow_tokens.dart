import 'package:flutter/material.dart';

import 'app_tokens.dart';
import 'app_typography.dart';

/// Sizes, colours and words' styles of the first pages: the welcome, the
/// wait for the card, what was found, the sign-up and the home's tour.
abstract final class StartFlow {
  static const heroCircle = 126.0;
  static const heroPicture = 112.0;
  static const heroGround = Color(0xFFF6E6CB);

  /// The found drinks' cards and their photos.
  static const cardEdge = Color(0xFFEFE5D8);
  static const photoGround = Color(0xFFF7F0E7);
  static const photoWidth = 60.0;
  static const photoHeight = 75.0;

  /// The strip that says the 술결 카드 has come.
  static const letterStrip = Color(0xFFF3E4D3);
  static const letterPaper = Color(0xFFFFFDFA);
  static const letterPaperEdge = Color(0xFFDCCBB9);
  static const letterLine = Color(0xFFCDB6A0);
  static const letterEnvelope = Color(0xFFE3C9A8);
  static const letterFold = Color(0xFFC8A67D);
  static const letterSeal = Color(0xFF76341C);

  static const agreeAll = Color(0xFFF5EDE3);
  static const fieldLine = Color(0xFFDCCDBD);
  static const wheelRow = 56.0;
  static const wheelOther = Color(0xFFA89A8D);
  static const genderChoice = 116.0;
  static const genderMark = 34.0;

  /// How often the tour reads where its spot is: pages slide in and lists
  /// arrive late.
  static const tourLookEvery = Duration(milliseconds: 80);
  static const tourDim = Color(0xA8261B15);

  /// The room the tour leaves around what it lights, and the room its
  /// bubble needs beside it.
  static const tourAround = 6.0;
  static const tourWordAround = 3.0;
  static const tourRoom = 210.0;
  static const tourCardRoom = 172.0;

  /// The mark on the word to touch, darker than its own underline.
  static const tourWord = Color(0x8CE2B04A);

  /// The tail of a term's balloon, and how far in its bookmark is.
  static const tourBalloonTail = Size(16, 8);
  static const tourBookmarkIn = 30.0;
  static const tourNote = Color(0xFFF3E6DA);
  static const tourQuiet = Color(0xFFE6D3C4);

  /// The first record's celebration: 결이 over a sheet of ten places, the
  /// first one filled.
  static const doneHeight = 216.0;
  static const doneMascot = 96.0;
  static const doneMascotTop = 6.0;
  static const doneBoard = 268.0;
  static const donePlaces = 5;
  static const doneRing = 2.5;
  static const doneBoardGround = letterPaper;
  static const donePlace = Color(0xFFF1E8DD);
  static const doneFilled = Color(0xFFF9EBD0);
  static const donePicture = Size(24, 30);

  /// Its confetti: the place from the middle and the top, the size, the
  /// turn in degrees and the colour.
  static const confetti = <(Offset, Size, double, Color)>[
    (Offset(-151, 58), Size(6, 13), 24, Color(0xFFE2B04A)),
    (Offset(-129, 24), Size(7, 7), 30, Color(0xFF8FB0C6)),
    (Offset(127, 24), Size(6, 12), 14, Color(0xFFC98A86)),
    (Offset(147, 62), Size(6, 13), -24, Color(0xFF9DB58A)),
  ];

  /// 결이's face over a card that could not be made, and its words.
  static const statusFace = 72.0;
  static const statusTitle = AppTextStyle(
    fontSize: 17,
    height: 24 / 17,
    fontWeight: FontWeight.w800,
    color: AppColors.textPrimary,
  );
  static const statusBody = AppTextStyle(
    fontSize: 14,
    height: 21 / 14,
    color: AppColors.textSecondary,
  );

  static const title = AppTextStyle(
    fontSize: 24,
    height: 33 / 24,
    fontWeight: FontWeight.w800,
    letterSpacing: -.5,
    color: AppColors.textPrimary,
  );

  static const lead = AppTextStyle(
    fontSize: 15,
    height: 23 / 15,
    color: AppColors.textSecondary,
  );
  static const note = AppTextStyle(
    fontSize: 14,
    height: 21 / 14,
    color: AppColors.textTertiary,
  );
  static const quietAction = AppTextStyle(
    fontSize: 14,
    height: 1.4,
    fontWeight: FontWeight.w600,
    color: AppColors.textTertiary,
  );
  static const waiting = AppTextStyle(
    fontSize: 20,
    height: 1.4,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );
  static const cardHeadline = AppTextStyle(
    fontSize: 21,
    height: 30 / 21,
    fontWeight: FontWeight.w800,
    letterSpacing: -.4,
    color: AppColors.textPrimary,
  );
  static const kindTab = AppTextStyle(
    fontSize: 17,
    height: 1.3,
    fontWeight: FontWeight.w600,
    color: AppColors.textTertiary,
  );
  static const place = AppTextStyle(
    fontSize: 17,
    height: 1.3,
    fontWeight: FontWeight.w800,
    color: AppColors.textTertiary,
  );
  static const drinkName = AppTextStyle(
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );
  static const drinkKind = AppTextStyle(
    fontSize: 13,
    height: 19 / 13,
    color: AppColors.textTertiary,
  );
  static const promise = AppTextStyle(
    fontSize: 14,
    height: 21 / 14,
    fontWeight: FontWeight.w600,
    color: AppColors.actionPrimary,
  );
  static const doneLine = AppTextStyle(
    fontSize: 15,
    height: 22 / 15,
    fontWeight: FontWeight.w600,
    color: AppColors.actionPrimary,
  );
  static const nameField = AppTextStyle(
    fontSize: 24,
    height: 1.4,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );
  static const nameHint = Color(0xFFB9AA9C);
  static const wheel = AppTextStyle(
    fontSize: 17,
    height: 1.3,
    fontWeight: FontWeight.w500,
    color: wheelOther,
  );
  static const wheelChosen = AppTextStyle(
    fontSize: 20,
    height: 1.3,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );
  static const agreement = AppTextStyle(
    fontSize: 15,
    height: 1.4,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
  );
  static const agreementAll = AppTextStyle(
    fontSize: 17,
    height: 1.4,
    fontWeight: FontWeight.w800,
    color: AppColors.textPrimary,
  );
  static const agreementTag = AppTextStyle(
    fontSize: 13,
    height: 1.4,
    fontWeight: FontWeight.w700,
    color: AppColors.actionPrimary,
  );
  static const agreementOpen = TextStyle(
    fontFamily: AppFonts.body,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 13,
    height: 1.4,
    color: AppColors.textTertiary,
    decoration: TextDecoration.underline,
  );
  static const tourTitle = AppTextStyle(
    fontSize: 17,
    height: 25 / 17,
    fontWeight: FontWeight.w700,
    color: AppColors.textOnPrimary,
  );
  static const tourBody = AppTextStyle(
    fontSize: 14,
    height: 21 / 14,
    color: tourNote,
  );
  static const tourCount = AppTextStyle(
    fontSize: 13,
    height: 20 / 13,
    color: tourQuiet,
  );
}
