import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

class AppColors {
  const AppColors._();

  static const textPrimary = Color(0xFF2A2320);
  static const textSecondary = Color(0xFF5E544D);
  static const textTertiary = Color(0xFF6F645C);
  static const textWarmTertiary = Color(0xFF76665C);

  /// Placeholder text in an empty field: light, so it is not read as
  /// something already written.
  static const textHint = Color(0xFFB2A9A2);

  /// The pencil lines of the home's drawings.
  static const illustrationLine = Color(0xFF8C8178);
  static const textOnPrimary = Color(0xFFFFFFFF);

  static const borderSubtle = Color(0xFFE7E1DC);
  static const borderStrong = Color(0xFFD9CFC8);

  /// The border of a field while it is typed in.
  static const borderFocused = textPrimary;

  /// The blinking cursor of every field, and the marks of a selection.
  static const inputCursor = Color(0xFF007AFF);

  static const actionPrimary = Color(0xFF654434);
  static const actionPrimaryStrong = Color(0xFF4C3327);
  static const actionDestructive = Color(0xFFA3402E);

  /// The button of a popup that deletes something for good.
  static const popupDelete = Color(0xFFA5483B);

  /// The notice at the bottom of the screen: dark, with its icon and its
  /// action in a light gold.
  static const notice = textPrimary;
  static const noticeAccent = Color(0xFFF3D9A4);

  /// The save button of a bottle's page: a clear tomato red that stands out
  /// from the page's low browns, white letters on it at 4.5:1.
  static const actionSave = Color(0xFFD6402F);

  /// Error text and error field borders. Not [actionPrimary]: the brand
  /// colour is brown, and an error must read as red.
  static const statusError = actionDestructive;
  static const controlInactive = Color(0xFFD6D2CF);

  /// The chosen step of a sensory gauge.
  static const gaugeChosen = Color(0xFF5B3A2E);

  // Shared app-header and help reference-screen colors.
  static const headerTitle = Color(0xFF4C3327);
  static const supportPlaceholder = textHint;
  static const supportIconWarm = Color(0xFF8C7A69);

  /// The smooth cream every page lies on (`AppPaper`).
  static const surfaceCanvas = Color(0xFFFAF8F5);
  static const surfacePrimary = Color(0xFFFFFFFF);

  // The home's warm-minimal bento surface (2026-12-22): a smooth cream
  // page, espresso ink and buttons, and warm sand cards.
  static const espresso = Color(0xFF2B1F18);
  static const warmSand = Color(0xFFEFE8DD);
  static const warmSandSoft = Color(0xFFF3EDE4);

  // The fit verdict pills: a soft fill and a deep word for each verdict.
  static const fitPerfectPill = Color(0xFFE1EAD9);
  static const fitPerfectInk = Color(0xFF3F5241);
  static const fitUnfamiliarPill = Color(0xFFF8EBC9);
  static const fitUnfamiliarInk = Color(0xFF8C6214);
  static const fitNeutralPill = Color(0xFFEDE6DC);
  static const fitNeutralInk = Color(0xFF665B4F);
  static const fitDisappointedPill = Color(0xFFF5DFDA);
  static const fitDisappointedInk = Color(0xFFA0463B);

  /// The 인기 라인업 cards: one soft pastel for each 주종, behind its icon.
  static const lineupWhisky = Color(0xFFF7ECD6);
  static const lineupSake = Color(0xFFE6EDF2);
  static const lineupWine = Color(0xFFF4E6E6);
  static const lineupTraditional = Color(0xFFE8EFE8);

  /// 앱 전역 기본 카드 배경색입니다. 베이지 화면 위에서 흰색으로 구분됩니다.
  static const surfaceCard = Color(0xFFFFFFFF);
  static const surfaceSoft = Color(0xFFF8F3EE);
  static const surfaceMuted = Color(0xFFF0ECE8);

  /// The search bar's pill and the chosen row of a list.
  static const searchBar = Color(0xFFF3EADF);
  static const selectedSoft = Color(0xFFF1E6DC);
  static const scrim = Color(0x94000000);

  // Profile interest selection.
  static const profileInterestSelectedSurface = Color(0xFFF7F1EE);
  static const profileInterestSelectedBorder = Color(0xFFCAB4A9);
  static const profileInterestSelectedIconSurface = Color(0xFFF8EDE8);
  static const profileInterestShadow = Color(0x0D6A3429);

  static const preferencePrimary = Color(0xFF3F5B45);

  // A two-way segmented control: its track, and the chosen side's shadow.
  static const segmentTrack = Color(0xFFF3EFEA);
  static const segmentSelectedShadow = Color(0x14000000);

  // 친구: parts told apart by the tone of their faces, not
  // by lines.

  /// A warm sand face: quieter buttons, a code's box, people's badges.
  static const socialSand = Color(0xFFEFEAE2);

  /// The box a six-digit code sits in.
  static const socialFace = Color(0xFFF3EFE8);

  /// A friend's note: the strip its bottle sits on, a reaction's edge, and
  /// the soft brown of the member's own reaction and of 친구 추가.
  static const socialBottleStrip = Color(0xFFF6EEE3);
  static const socialReactionEdge = Color(0xFFE6DACB);
  static const socialBrownSoft = Color(0xFFF1E6DC);

  /// The faintest brown edge a white card may have.
  static const socialCardEdge = Color(0x145A3E31);

  /// Blocking and errors: a brick red with the colour taken down.
  static const socialDanger = Color(0xFFB84A39);

  /// The faces of people's initials, in calm earth tones.
  static const socialAvatars = <Color>[
    Color(0xFFC4CDB8),
    Color(0xFFE2D3BC),
    Color(0xFFDDB6A3),
    Color(0xFFCDB8AC),
  ];
}

class AppDataColors {
  const AppDataColors._();

  // Wine keeps its own colour: the brand colour is now brown and would read
  // as whisky in a chart.
  static const wine = Color(0xFF6F1422);
  static const whisky = Color(0xFFC87905);
  static const sake = Color(0xFF5D91B5);
  static const traditional = Color(0xFF7FA065);
  static const other = Color(0xFF8A8A8A);
}

class AppFonts {
  const AppFonts._();

  /// Pretendard cut to the 400–700 weights the app draws, renamed as the
  /// font's licence asks of a changed copy. One file holds every weight.
  static const display = 'SoolgyulSans';
  static const body = 'SoolgyulSans';

  /// Only the emoji the app writes, cut from Noto Color Emoji. Phones draw
  /// emoji from their own font; a browser has none, and without this the
  /// web engine fetched the whole Noto emoji font from Google the first
  /// time an emoji appeared, showing boxes until it arrived.
  static const emoji = 'NotoColorEmoji';

  static const fallback = kIsWeb ? <String>[emoji] : <String>[];
}

class AppRadii {
  const AppRadii._();

  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const control = 14.0;
  static const compactCard = 18.0;
  static const card = 22.0;

  /// The white card a list of drinks lies on, and a photo in its rows.
  static const listCard = 24.0;
  static const listPhoto = 16.0;

  /// A white card of 노트 수정, and a tile on it.
  static const noteCard = 20.0;
  static const largeCard = 26.0;

  /// The white cards of 내 정보 and the pages it leads to.
  static const pageCard = 28.0;
  static const chip = 999.0;

  /// A search bar drawn as a full pill.
  static const pill = 999.0;
  static const sheet = 28.0;

  /// A popup in the middle of the screen, and the wide buttons on it and on
  /// a sheet.
  static const popup = 28.0;
  static const popupButton = 18.0;

  /// The notice at the bottom of the screen.
  static const notice = 16.0;

  /// 친구: a card, a button, a sheet's top corners.
  static const socialCard = 16.0;
  static const socialButton = 14.0;

  /// The square behind an option's icon in a choice sheet.
  static const optionIcon = 12.0;
}

class AppSpacing {
  const AppSpacing._();

  static const xxs = 2.0;
  static const xs = 4.0;
  static const s6 = 6.0;
  static const sm = 8.0;
  static const s10 = 10.0;
  static const md = 12.0;
  static const s14 = 14.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
  static const xxxl = 32.0;
  static const massive = 48.0;
  static const screenX = 22.0;
  static const sheetX = 24.0;

  /// 친구: the page's sides, and the room between sections.
  static const socialX = 20.0;
  static const socialSection = 28.0;
  static const navHeight = 58.0;
}

class AppSizes {
  const AppSizes._();

  static const minimumTapTarget = 44.0;
  static const headerHeight = 64.0;
  static const headerButton = 48.0;
  static const headerIcon = 24.0;
  static const menuRowHeight = 52.0;

  /// 친구: a button's height, a person's initial, a code's slot.
  static const socialButton = 52.0;

  static const socialButtonSlim = 48.0;

  /// The square behind an option's icon in a choice sheet.
  static const optionIconBox = 44.0;
  static const socialAvatar = 38.0;

  /// 내 정보's profile row, the profile page's photo and its camera badge.
  static const profileRowAvatar = 60.0;
  static const profileEditAvatar = 104.0;
  static const profileCameraBadge = 36.0;

  /// The face of a fit verdict over its pill at the right of a list row.
  static const fitBadgeFace = 36.0;

  /// The 결이 that peeks over the verdict pill on the detail's card.
  static const fitPeekHeight = 34.0;
  static const fitPeekWidth = 50.0;

  /// How far 결이's paws lie over the top edge of the pill it holds.
  static const fitPeekPawOverlap = 3.0;

  /// How far the verdict pill hangs above the detail card's top border.
  static const fitVerdictPillLift = 8.0;

  /// The room between the card's top border and its summary, clearing the
  /// part of the pill that lies inside the card and a small gap.
  static const fitVerdictCardTop = 28.0;

  /// A large avatar's initial, as a share of the avatar.
  static const avatarInitialRatio = .4;
  static const socialAvatarSm = 24.0;

  /// The friend's photo at the head of a note on the feed.
  static const socialAvatarNote = 38.0;

  /// The faces in 내 친구 관리's lists.
  static const socialAvatarList = 36.0;

  static const socialSlot = 48.0;
  static const iconXs = 14.0;
  static const iconSm = 16.0;
  static const iconMd = 20.0;
  static const iconLg = 24.0;
  static const iconXxl = 32.0;
}

class AppDurations {
  const AppDurations._();

  static const fast = Duration(milliseconds: 120);
  static const standard = Duration(milliseconds: 200);
  static const slow = Duration(milliseconds: 360);

  /// A card 결이 brings, sliding up into its place.
  static const enter = Duration(milliseconds: 550);
}

class AppShadows {
  const AppShadows._();

  /// 친구: a white card's faint, warm lift.
  static const socialCard = <BoxShadow>[
    BoxShadow(color: Color(0x0A2D1E14), blurRadius: 10, offset: Offset(0, 2)),
  ];

  static const card = <BoxShadow>[
    BoxShadow(color: Color(0x0D6F4A35), blurRadius: 10, spreadRadius: .1),
    BoxShadow(color: Color(0x086F4A35), blurRadius: 22, offset: Offset(0, 6)),
  ];

  static const floatingControl = <BoxShadow>[
    BoxShadow(color: Color(0x16000000), blurRadius: 18, offset: Offset(0, 6)),
  ];

  /// A term's balloon floats over the text it explains: a clear drop and a
  /// tight contact shadow, so it reads as lifted off the page.
  static const balloon = <BoxShadow>[
    BoxShadow(color: Color(0x2E3A2418), blurRadius: 24, offset: Offset(0, 10)),
    BoxShadow(color: Color(0x1F3A2418), blurRadius: 4, offset: Offset(0, 1)),
  ];

  static const profileInterestCard = <BoxShadow>[
    BoxShadow(
      color: AppColors.profileInterestShadow,
      blurRadius: 8,
      offset: Offset(0, 3),
    ),
  ];
}

/// 친구: a friend's note page and the feed's first-run list.
class AppFriendsLayout {
  const AppFriendsLayout._();

  /// A friend's note page: the width kept for text.
  static const noteReadable = 520.0;
}

/// The pull-down menu under a button (`showAppMenu`).
class AppMenu {
  const AppMenu._();

  static const radius = 20.0;
  static const duration = Duration(milliseconds: 180);
  static const scaleFrom = .8;

  /// Clear light glass: the blur behind shows through it.
  static const fill = Color(0x8CFFFFFF);

  /// The thin line between two rows, light on the glass.
  static const divider = Color(0x33503C28);
}

/// The home search bar's photo menu: a compact glass card that drops under
/// the camera button, with its two ways in (the label camera and the album).
class AppFindMenu {
  const AppFindMenu._();

  static const width = 236.0;
  static const gap = 8.0;
  static const screenEdge = 8.0;
  static const radius = AppRadii.card;
  static const duration = AppDurations.standard;
  static const scaleFrom = .92;
  static const iconBox = 34.0;

  /// A warm espresso dim behind the popover, so the cream page recedes
  /// and the floating menu stands forward.
  static const barrier = Color(0x262B1F18);

  /// Crisp translucent white over the blurred page: opaque enough that
  /// the page's text no longer muddies behind the menu's rows.
  static const fill = Color(0xE8FFFFFF);

  /// A soft espresso rim, visible on white and cream alike.
  static const border = Color(0x1F2B1F18);
  static const divider = AppMenu.divider;

  /// A soft lifted shadow with a tighter contact edge, like a native menu.
  static const shadow = <BoxShadow>[
    BoxShadow(color: Color(0x332B1F18), blurRadius: 28, offset: Offset(0, 12)),
    BoxShadow(color: Color(0x142B1F18), blurRadius: 6, offset: Offset(0, 2)),
  ];
}

/// The centred glass popup that asks for one pick or one yes/no
/// (`showAppChoices`, `showAppConfirm`).
class AppChoicePopup {
  const AppChoicePopup._();

  static const maxWidth = 340.0;
  static const margin = 24.0;
  static const radius = 28.0;
  static const pillHeight = 52.0;
  static const panelBlur = 28.0;
  static const scaleFrom = .94;
  static const checkSize = 20.0;

  /// Warm ivory, see-through, over the blurred page.
  static const panelFill = Color(0xB8FAF5EC);
  static const panelEdge = Color(0x80FFFFFF);
  static const pillFill = Color(0x1F5A3E31);
  static const pillPressed = Color(0x335A3E31);
  static const scrim = Color(0x33100B08);
  static const shadow = Color(0x26000000);
  static const shadowBlur = 32.0;
}

/// The record's questions and what is written with the same parts: the
/// knob gauges, the small aroma chips and the cards 결이 brings.
class AppQuestionColors {
  const AppQuestionColors._();

  static const card = Color(0xFFFFFDF9);
  static const cardEdge = Color(0xFFEFE5D8);
  static const cardShadow = Color(0x0D50321E);

  /// The fill of whatever is picked, and of a row that opens a sheet.
  static const picked = Color(0xFFF1E6DC);
  static const chipEdge = Color(0xFFD6C8BA);
  static const quietText = Color(0xFF7C6C61);
  static const chevron = Color(0xFF8B7B6F);

  /// The line around a box to write in, dark enough to see where to touch,
  /// and the hint inside it.
  static const fieldLine = Color(0xFFA08D7F);
  static const fieldHint = Color(0xFF7D7067);

  /// A segment of the header's bar that is not reached yet.
  static const stepAhead = Color(0xFFEADDCE);

  static const gaugeTrack = Color(0xFFEDE5DD);
  static const gaugeDot = Color(0xFFC5B8AB);
  static const gaugeDotPassed = Color(0xFFA4907C);
  static const gaugeKnob = Color(0xFFFDFBF8);
  static const gaugeKnobShadow = Color(0x473C2314);
  static const gaugeEnd = Color(0xFF8B7D73);

  /// 내 술 취향: a dot under the band of the liked steps, and the ring on a
  /// step that was minded.
  static const gaugeDotLiked = Color(0xFFC9A994);
  static const gaugeMinded = Color(0xFFC4695B);
  static const gaugeMindedFill = Color(0xFFFBEEEA);

  /// 재음용 의사: 있음, 애매함, 없음.
  static const again = Color(0xFFE6EEDD);
  static const unsure = Color(0xFFF8EBD2);
  static const notAgain = Color(0xFFF4E4E3);

  /// A 탁주 in a glass, from clear to thick.
  static const cloudLow = Color(0xFFEEEBE0);
  static const cloudMid = Color(0xFFF3EAD3);
  static const cloudHigh = Color(0xFFE6D5AE);

  /// The faces of the aroma families.
  static const familyFruit = Color(0xFFF4E4E3);
  static const familySweet = Color(0xFFF8EBD2);
  static const familyWood = Color(0xFFEEE0CF);
  static const familyGreen = Color(0xFFE4E8E2);
}
