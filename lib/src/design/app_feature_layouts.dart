import 'app_tokens.dart';

/// 기록 탭 루트 화면의 콘텐츠 간격 규격입니다.
abstract final class PreferenceLayoutSpacing {
  static const contentHorizontal = AppSpacing.screenX;
  static const sectionToContent = AppSpacing.lg;
  static const sectionGap = AppSpacing.xl;
}

/// 마이페이지 루트 화면의 프로필·섹션·카드 간격 규격입니다.
abstract final class ProfileLayoutSpacing {
  /// Between two cards of the tab.
  static const cardGap = AppSpacing.md;
  static const bottom = AppSpacing.xxl;
}
