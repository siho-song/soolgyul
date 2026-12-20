import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../features/onboarding/presentation/widgets/onboarding_buttons.dart';
import '../features/profile/data/profile_edit_words.dart';
import '../features/onboarding/presentation/sensory_questionnaire_screen.dart';
import '../navigation/app_route.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_icon_button.dart';
import '../widgets/app_top_bar.dart';
import '../features/taste_fit/presentation/fit_judgments_screens.dart'
    show fitJudgmentsTitle;

abstract final class AppHeaderPolicy {
  static AppTopBar _onboardingStepHeader(
    VoidCallback onBack, {
    List<Widget> actions = const <Widget>[],
  }) {
    return AppTopBar.back(
      onPressed: onBack,
      center: const OnboardingBrandHeader(centered: true),
      actions: actions,
    );
  }

  /// SKIP for the question screens, only while the shown question allows it.
  static List<Widget> _skipActions(ValueListenable<SensorySkip?>? skip) =>
      skip == null
      ? const <Widget>[]
      : <Widget>[SensorySkipHeaderAction(skip: skip)];

  static AppTopBar _resultHeader({
    required VoidCallback? onBack,
    required List<Widget> actions,
    VoidCallback? onClose,
    VoidCallback? onEditBack,
  }) {
    // A note being written leads back to the note, read.
    if (onEditBack != null) {
      return AppTopBar.back(onPressed: onEditBack, actions: actions);
    }
    // In the app a finished card closes with an X, under no logo.
    if (onClose != null) {
      return AppTopBar.close(onPressed: onClose, actions: actions);
    }
    const logo = OnboardingBrandHeader(centered: true);
    if (onBack == null) {
      return AppTopBar.logo(
        logo: logo,
        logoAlignment: Alignment.center,
        actions: actions,
      );
    }
    return AppTopBar.back(onPressed: onBack, center: logo, actions: actions);
  }

  static PreferredSizeWidget? build({
    required AppRoute route,
    required VoidCallback onBack,
    VoidCallback? onEditorialInstagram,
    ValueListenable<SensorySkip?>? sensorySkip,
    List<Widget> resultActions = const <Widget>[],
    List<Widget> fitJudgmentsActions = const <Widget>[],
    List<Widget> tasteFitDetailActions = const <Widget>[],
    bool resultShowsSavedCard = false,
    VoidCallback? resultOnClose,
    VoidCallback? resultEditBack,
    bool resultCanGoBack = false,
    bool welcomeCanGoBack = false,
  }) {
    return switch (route) {
      AppRoute.appLoading => null,
      AppRoute.appLogin => const AppTopBar.logo(
        logo: OnboardingBrandHeader(centered: true),
        logoAlignment: Alignment.center,
      ),
      AppRoute.onboardingWelcome =>
        welcomeCanGoBack
            ? _onboardingStepHeader(onBack)
            : const AppTopBar.logo(
                logo: OnboardingBrandHeader(),
                logoAlignment: Alignment.center,
              ),
      // A record after the first walks the same pages under the same
      // header as the first one.
      AppRoute.onboardingSearch ||
      AppRoute.onboardingQuestions ||
      AppRoute.recordSearch ||
      AppRoute.recordQuestions => _onboardingStepHeader(
        onBack,
        actions: _skipActions(sensorySkip),
      ),
      AppRoute.profileSetup => _onboardingStepHeader(onBack),
      // A saved card's header carries its 더보기; one opened again from a
      // list also leads back to it. So does a new card that could
      // not be made: back to its questions. A card being made, or just
      // made, has no way back.
      AppRoute.onboardingResult => _resultHeader(
        onBack: resultShowsSavedCard || resultCanGoBack ? onBack : null,
        actions: resultActions,
        onClose: resultOnClose,
        onEditBack: resultEditBack,
      ),
      AppRoute.home ||
      AppRoute.preference ||
      AppRoute.explore ||
      AppRoute.profile => null,
      AppRoute.supportInquiry => AppTopBar.back(
        onPressed: onBack,
        title: '문의하기',
      ),
      AppRoute.policy => AppTopBar.back(onPressed: onBack, title: '설정'),
      AppRoute.profileEdit => AppTopBar.back(onPressed: onBack, title: '프로필'),
      AppRoute.tasteFitSearch => AppTopBar.back(
        onPressed: onBack,
        title: '내게 맞는 술 찾기',
      ),
      AppRoute.editorialArticle => AppTopBar.back(
        onPressed: onBack,
        actions: <Widget>[
          if (onEditorialInstagram != null)
            AppIconButton(
              glass: true,
              key: const ValueKey<String>('editorial-article-instagram'),
              icon: AppIconAsset.instagram,
              onPressed: onEditorialInstagram,
              tooltip: '인스타그램에서 보기',
              tone: AppIconButtonTone.ink,
            ),
        ],
      ),
      AppRoute.historySearch => AppTopBar.back(
        onPressed: onBack,
        title: '기록 검색',
      ),
      AppRoute.savedDrinks => AppTopBar.back(
        onPressed: onBack,
        title: ProfileEditWords.savedDrinksRow,
      ),
      AppRoute.fitJudgments => AppTopBar.back(
        onPressed: onBack,
        title: fitJudgmentsTitle,
        actions: fitJudgmentsActions,
      ),
      AppRoute.savedTerms => AppTopBar.back(
        onPressed: onBack,
        title: '나의 용어 사전',
      ),
      AppRoute.tasteFitDetail => AppTopBar.back(
        onPressed: onBack,
        actions: tasteFitDetailActions,
      ),
    };
  }
}
