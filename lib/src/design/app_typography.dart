import 'package:flutter/material.dart';

import 'app_tokens.dart';

/// The common base for intentional one-off text styles.
///
/// Prefer a semantic role from [AppTextStyles]. Use this class only when a
/// screen needs a measured variant that is not yet shared by another screen.
class AppTextStyle extends TextStyle {
  const AppTextStyle({
    super.fontSize,
    super.fontWeight,
    super.height,
    super.letterSpacing,
    super.color = AppColors.textPrimary,
    super.fontFamily = AppFonts.body,
    super.fontFamilyFallback = AppFonts.fallback,
  });
}

class AppTextStyles {
  const AppTextStyles._();

  // --- Shared titles ---

  /// 각 화면의 본문 최상단 페이지 제목에 사용합니다.
  static const screenTitle = TextStyle(
    fontFamily: AppFonts.display,
    fontSize: 28,
    height: 1.2,
    fontWeight: FontWeight.w800,
    color: AppColors.textPrimary,
  );

  /// The name of a main tab at the top left of its page.
  static const tabTitle = TextStyle(
    fontFamily: AppFonts.display,
    fontSize: 20,
    height: 1.25,
    fontWeight: FontWeight.w800,
    color: AppColors.textPrimary,
  );

  /// 앱의 모든 공통 헤더 제목에 사용합니다.
  static const appHeaderTitle = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 17,
    height: 1.1,
    fontWeight: FontWeight.w800,
    color: AppColors.textPrimary,
  );

  /// 한 화면 안에서 가장 큰 콘텐츠 구역을 구분할 때 사용합니다.
  static const sectionTitle = TextStyle(
    fontSize: 18,
    height: 1.35,
    fontWeight: FontWeight.w800,
    color: AppColors.textPrimary,
  );

  /// 밀도가 높은 화면의 작은 콘텐츠 구역을 구분할 때 사용합니다.
  static const sectionTitleSm = TextStyle(
    fontSize: 14,
    height: 1.35,
    fontWeight: FontWeight.w800,
    color: AppColors.textPrimary,
  );

  /// The heading of a card 결이 brings, and of a family of aromas.
  static const questionCardTitle = TextStyle(
    fontSize: 15,
    height: 22 / 15,
    fontWeight: FontWeight.w700,
    letterSpacing: -.3,
    color: AppColors.textPrimary,
  );

  /// 섹션 제목 오른쪽의 자세히 보기·더보기 동작에 사용합니다.
  static const sectionAction = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w700,
    color: AppColors.actionPrimaryStrong,
  );

  /// 카드 내부의 대표 제목에 사용합니다.
  static const cardTitle = TextStyle(
    fontSize: 16,
    height: 1.4,
    fontWeight: FontWeight.w800,
    color: AppColors.textPrimary,
  );

  /// 내 술 취향: the nickname, a card's heading, a nickname among the ones
  /// before it, a sentence, and the small words around them.
  static const tasteNickname = TextStyle(
    fontSize: 25,
    height: 34 / 25,
    fontWeight: FontWeight.w700,
    letterSpacing: -.6,
    color: AppColors.textPrimary,
  );
  static const tasteHeading = TextStyle(
    fontSize: 18,
    height: 26 / 18,
    fontWeight: FontWeight.w700,
    letterSpacing: -.4,
    color: AppColors.textPrimary,
  );
  static const tasteMoment = TextStyle(
    fontSize: 17,
    height: 25 / 17,
    fontWeight: FontWeight.w700,
    letterSpacing: -.2,
    color: AppColors.textPrimary,
  );
  static const tasteLine = TextStyle(
    fontSize: 14,
    height: 21 / 14,
    fontWeight: FontWeight.w500,
    letterSpacing: -.2,
    color: AppColors.textSecondary,
  );
  static const tasteSmall = TextStyle(
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w500,
    letterSpacing: -.2,
    color: AppColors.textWarmTertiary,
  );

  /// 마이페이지와 설정 화면의 메뉴 항목 제목에 사용합니다.
  static const menuItemTitle = AppTextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w700,
  );

  /// A drink's name and its line of facts on a list card.
  static const drinkListName = TextStyle(
    fontSize: 16,
    height: 23 / 16,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );
  static const drinkListFacts = TextStyle(
    fontSize: 13,
    height: 19 / 13,
    fontWeight: FontWeight.w500,
    color: AppColors.textWarmTertiary,
  );

  /// How many a list holds, small over its card, and a note under one.
  static const listCount = TextStyle(
    fontFamily: AppFonts.body,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 13,
    height: 1.4,
    fontWeight: FontWeight.w600,
    color: AppColors.textWarmTertiary,
  );

  /// 찾으시는 와인이 맞나요?: the wine's name, its kind and the facts' names,
  /// a fact, and the year typed.
  static const wineConfirmName = TextStyle(
    fontSize: 18,
    height: 26 / 18,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );
  static const wineConfirmKind = TextStyle(
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w500,
    color: AppColors.textWarmTertiary,
  );
  static const wineConfirmFact = TextStyle(
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );
  static const wineConfirmYear = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  /// The title over a drink search, and an empty search's line and button.
  static const searchTitle = TextStyle(
    fontFamily: AppFonts.display,
    fontSize: 20,
    height: 1.4,
    fontWeight: FontWeight.w800,
    color: AppColors.textPrimary,
  );
  static const searchEmptyLine = TextStyle(
    fontSize: 15,
    height: 1.5,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );
  static const searchEmptyAction = TextStyle(
    fontFamily: AppFonts.body,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 14,
    fontWeight: FontWeight.w700,
  );

  // --- Shared body, input and label text ---

  /// 일반 본문보다 조금 크고 강조된 설명 문구에 사용합니다.
  static const bodyLarge = TextStyle(
    fontSize: 14,
    height: 1.55,
    fontWeight: FontWeight.w700,
    color: AppColors.textSecondary,
  );

  /// 목록 항목이나 상태 화면처럼 작은 덩어리의 제목에 사용합니다.
  static const itemTitle = TextStyle(
    fontSize: 15,
    height: 1.4,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  /// 제목 옆이나 아래에 붙는 연한 설명에 사용합니다.
  static const bodyMuted = TextStyle(
    fontSize: 14,
    height: 1.5,
    fontWeight: FontWeight.w500,
    color: AppColors.textTertiary,
  );

  /// 화면과 카드에서 사용하는 기본 본문 문구에 사용합니다.
  static const body = TextStyle(
    fontSize: 14,
    height: 1.5,
    fontWeight: FontWeight.w600,
    color: AppColors.textSecondary,
  );

  /// 기본 입력창에 사용자가 입력한 문구에 사용합니다.
  static const textFieldText = TextStyle(
    fontSize: 14,
    height: 1.55,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
  );

  /// 금액처럼 숫자 하나만 받는 밑줄 입력칸의 숫자에 사용합니다.
  static const amountInput = TextStyle(
    fontSize: 16,
    height: 1.5,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  /// 기본 입력창에 아직 값이 없을 때 표시하는 힌트 문구에 사용합니다.
  static const textFieldHint = TextStyle(
    fontSize: 14,
    height: 1.55,
    fontWeight: FontWeight.w500,
    color: AppColors.textHint,
  );

  /// 술 기록 질문의 제목 아래에서 질문의 맥락을 설명할 때 사용합니다.
  static const recordingQuestionDescription = TextStyle(
    fontSize: 14,
    height: 1.55,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
  );

  /// 작은 상태값이나 짧은 보조 라벨에 사용합니다.
  static const labelSmall = TextStyle(
    fontSize: 12,
    height: 1.3,
    fontWeight: FontWeight.w700,
    color: AppColors.textSecondary,
  );

  /// 가장 낮은 단계의 부가 정보와 안내 문구에 사용합니다.
  static const caption = TextStyle(
    fontSize: 14,
    height: 1.35,
    fontWeight: FontWeight.w500,
    color: AppColors.textTertiary,
  );

  /// The name under a picture tile of 내 정보.
  static const profileTileName = TextStyle(
    fontSize: 13,
    height: 1.4,
    letterSpacing: -.26,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  /// The label over a card's field in 문의하기.
  static final supportCardLabel = supportFieldLabel.copyWith(
    fontSize: 14,
    color: AppColors.textPrimary,
  );

  /// 문의 작성 폼 맨 위의 안내에 사용합니다.
  static const supportIntro = TextStyle(
    fontFamily: AppFonts.body,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 14,
    height: 22 / 14,
    fontWeight: FontWeight.w500,
    color: AppColors.textWarmTertiary,
  );

  /// 문의 작성 폼의 필드 이름에 사용합니다.
  static const supportFieldLabel = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 13,
    height: 1.4,
    letterSpacing: -0.1,
    fontWeight: FontWeight.w700,
    color: AppColors.headerTitle,
  );

  /// 문의 작성 폼의 입력값에 사용합니다.
  static const supportFieldText = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 15,
    height: 1.5,
    letterSpacing: -0.15,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  /// 문의 작성 폼의 플레이스홀더에 사용합니다.
  static const supportFieldHint = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 15,
    height: 1.5,
    letterSpacing: -0.1,
    fontWeight: FontWeight.w400,
    color: AppColors.supportPlaceholder,
  );

  // --- Onboarding ---

  /// 온보딩 화면의 가장 큰 질문 또는 안내 제목에 사용합니다.
  static const onboardingTitle = TextStyle(
    fontFamily: AppFonts.display,
    fontSize: 23,
    height: 1.35,
    fontWeight: FontWeight.w800,
    color: AppColors.textPrimary,
  );

  /// 온보딩 화면의 기본 설명 문구에 사용합니다.
  static const onboardingBody = TextStyle(
    fontSize: 14,
    height: 1.55,
    color: AppColors.textSecondary,
    fontWeight: FontWeight.w400,
  );

  /// 온보딩 선택지의 기본 라벨에 사용합니다.
  static const onboardingOptionLabel = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 14,
    height: 1.4,
    color: AppColors.textPrimary,
    fontWeight: FontWeight.w600,
  );

  /// The chosen one keeps the text's own dark: its mark, bar and
  /// underline say it is chosen, and the name is only bolder.
  static const onboardingOptionLabelSelected = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 14,
    height: 1.4,
    color: AppColors.textPrimary,
    fontWeight: FontWeight.w800,
  );

  // --- Modals and buttons ---

  /// 바텀 시트의 제목에 사용합니다. 팝업 제목은 [popupTitle]입니다.
  static const sheetTitle = TextStyle(
    fontSize: 21,
    height: 1.43,
    fontWeight: FontWeight.w800,
    color: AppColors.textPrimary,
  );

  /// 바텀 시트와 팝업의 제목 아래 설명 문구에 사용합니다.
  static const sheetBody = TextStyle(
    fontSize: 15,
    height: 1.5,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
  );

  /// 가운데 팝업의 제목에 사용합니다.
  static const popupTitle = TextStyle(
    fontSize: 19,
    height: 1.47,
    fontWeight: FontWeight.w800,
    color: AppColors.textPrimary,
  );

  /// 모달과 바텀 시트의 설명 문구에 사용합니다.
  static const modalBody = TextStyle(
    fontSize: 14,
    height: 1.5,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  // 친구.

  /// An invitation's name, as a ticket shows it.
  static const socialTitle = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 22,
    fontWeight: FontWeight.w800,
    height: 1.35,
    color: AppColors.textPrimary,
  );

  /// A person's name in a list.
  static const socialName = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    height: 1.4,
    color: AppColors.textPrimary,
  );

  /// The feed's 친구 · 매거진, the chosen one.
  static const feedTab = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 20,
    fontWeight: FontWeight.w800,
    height: 1.35,
    color: AppColors.textPrimary,
  );

  /// 친구 추가 on the feed's header.
  static const feedAddFriend = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 13,
    fontWeight: FontWeight.w700,
    height: 1.3,
    color: AppColors.actionPrimary,
  );

  /// The friend's name and the day on a note's card.
  static const feedFriendName = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 15,
    fontWeight: FontWeight.w700,
    height: 1.4,
    color: AppColors.textPrimary,
  );

  static const feedDay = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.4,
    color: AppColors.textWarmTertiary,
  );

  /// 총평 on a note's card.
  static const feedNoteLine = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 17,
    fontWeight: FontWeight.w500,
    height: 27 / 17,
    letterSpacing: -.17,
    color: AppColors.textPrimary,
  );

  /// How it was drunk and with what.
  static const feedTag = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 20 / 14,
    color: AppColors.textSecondary,
  );

  /// The bottle on a note's card: its name, what it is, its stars.
  static const feedBottleName = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    height: 22 / 16,
    letterSpacing: -.32,
    color: AppColors.textPrimary,
  );

  static const feedBottleFact = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    height: 19 / 13,
    color: AppColors.textWarmTertiary,
  );

  static const feedBottleStars = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 16,
    fontWeight: FontWeight.w800,
    height: 1.4,
    color: AppColors.textPrimary,
  );

  /// A small chip's word, a badge's word.
  static const socialChip = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 12,
    fontWeight: FontWeight.w700,
    height: 1.3,
    color: AppColors.actionPrimary,
  );

  /// A button's word.
  static const socialButton = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    height: 1.3,
  );

  /// 기본 크기 버튼의 텍스트에 사용합니다.
  static const buttonLabel = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 16,
    color: AppColors.textOnPrimary,
    fontWeight: FontWeight.w700,
  );

  // --- Profile ---

  /// 마이페이지 프로필 영역의 사용자 닉네임에 사용합니다.
  static const profileName = TextStyle(
    fontFamily: AppFonts.display,
    fontSize: 18,
    height: 1.2,
    fontWeight: FontWeight.w800,
    color: AppColors.textPrimary,
  );

  /// 내 정보 탭의 프로필 줄에서 닉네임에 사용합니다.
  static const profileRowName = TextStyle(
    fontFamily: AppFonts.display,
    fontSize: 18,
    height: 26 / 18,
    fontWeight: FontWeight.w800,
    color: AppColors.textPrimary,
  );

  /// 카드 안의 작은 설명 문단에 사용합니다.
  static const detail = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 15,
    height: 1.55,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  /// 설명 문단의 각주처럼 작게 붙는 이름에 사용합니다.
  static const shareLabel = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 11,
    height: 1.3,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  // --- 노트 수정 ---

  /// The name over a box, of a card and on a tile.
  static const noteEditLabel = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  /// What is written in a box, and its hint.
  static const noteEditField = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const noteEditHint = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w500,
    color: AppQuestionColors.fieldHint,
  );

  /// Lines of prose, lighter than a single value.
  static const noteEditProse = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 16,
    height: 1.5,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
  );

  /// What a closed card says was chosen.
  static const noteEditValue = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 14,
    height: 1.5,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
  );

  /// The line of facts under the bottle's name.
  static const noteEditFacts = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w400,
    color: AppColors.textTertiary,
  );

  /// The number the stars make.
  static const noteEditRating = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 22,
    height: 26 / 22,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  /// The heading over the cards of what was sensed.
  static const noteEditSection = TextStyle(
    fontFamily: AppFonts.body,
    fontSize: 17,
    height: 24 / 17,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  // --- History calendar and records ---

  /// 히스토리 달력의 동그라미 아래 날짜 숫자에 사용합니다.
  static const historyCalendarDay = TextStyle(
    fontSize: 11,
    height: 1.3,
    fontWeight: FontWeight.w500,
    color: AppColors.textWarmTertiary,
  );

  /// 하루에 여러 병을 기록했을 때 동그라미에 붙는 `+1` 표시에 사용합니다.
  static const historyCalendarOverflow = TextStyle(
    fontSize: 10,
    height: 1,
    fontWeight: FontWeight.w800,
    color: AppColors.textOnPrimary,
  );

  /// 히스토리 기록 한 줄의 별점·주종·함께한 사람과 기록 개수에 사용합니다.
  static const historyRecordMeta = TextStyle(
    fontSize: 13,
    height: 1.5,
    fontWeight: FontWeight.w600,
    color: AppColors.textWarmTertiary,
  );
}
