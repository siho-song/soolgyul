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

  /// The average colour of the page's paper (`AppPaper`): what a part
  /// painted in one colour takes to match the page.
  static const surfaceCanvas = Color.fromRGBO(251, 248, 244, 1);
  static const surfacePrimary = Color(0xFFFFFFFF);

  /// 앱 전역 기본 카드 배경색입니다. 베이지 화면 위에서 흰색으로 구분됩니다.
  static const surfaceCard = Color(0xFFFFFFFF);
  static const surfaceSoft = Color(0xFFF8F3EE);
  static const surfaceMuted = Color(0xFFF0ECE8);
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

  static const display = 'Pretendard';
  static const body = 'Pretendard';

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
  static const largeCard = 26.0;
  static const chip = 999.0;
  static const sheet = 26.0;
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
  static const navHeight = 58.0;
}

class AppSizes {
  const AppSizes._();

  static const minimumTapTarget = 44.0;
  static const headerHeight = 64.0;
  static const headerButton = 48.0;
  static const headerIcon = 24.0;
  static const menuRowHeight = 52.0;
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
}

class AppShadows {
  const AppShadows._();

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
