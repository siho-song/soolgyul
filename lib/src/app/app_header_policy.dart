import 'package:flutter/material.dart';

import '../features/my_taste/data/my_taste_words.dart';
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
  static AppTopBar _onboardingStepHeader(VoidCallback onBack) => AppTopBar.back(
    onPressed: onBack,
    center: const OnboardingBrandHeader(centered: true),
  );

  /// The questions' header: how far they are at the centre, and 건너뛰기
  /// only while the shown question allows it. A record after the first
  /// walks the same pages under the same header as the first one.
  static AppTopBar _questionsHeader(
    VoidCallback onBack,
    SensorySkipNotifier? questions,
  ) => questions == null
      ? _onboardingStepHeader(onBack)
      : AppTopBar.back(
          onPressed: onBack,
          center: SensoryStepBar(step: questions.step),
          actions: <Widget>[SensorySkipHeaderAction(skip: questions)],
        );

  static AppTopBar _resultHeader({
    required VoidCallback? onBack,
    required List<Widget> actions,
    VoidCallback? onClose,
    VoidCallback? onEditBack,
  }) {
    // A note being written leads back to the note, read.
    if (onEditBack != null) {
      return AppTopBar.back(
        onPressed: onEditBack,
        title: '노트 수정',
        actions: actions,
      );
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
    SensorySkipNotifier? sensorySkip,
    List<Widget> resultActions = const <Widget>[],
    List<Widget> fitJudgmentsActions = const <Widget>[],
    List<Widget> tasteFitDetailActions = const <Widget>[],
    bool resultShowsSavedCard = false,
    VoidCallback? resultOnClose,
    VoidCallback? resultEditBack,
    bool resultCanGoBack = false,
    bool welcomeCanGoBack = false,
    bool loginCanGoBack = false,
    bool resultWithoutHeader = false,
    Widget? setupProgress,
  }) {
    return switch (route) {
      AppRoute.appLoading => null,
      // Opened from the welcome page, the login leads back to it.
      AppRoute.appLogin =>
        loginCanGoBack
            ? _onboardingStepHeader(onBack)
            : const AppTopBar.logo(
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
      AppRoute.onboardingQuestions ||
      AppRoute.recordQuestions => _questionsHeader(onBack, sensorySkip),
      AppRoute.onboardingSearch ||
      AppRoute.recordSearch => AppTopBar.back(onPressed: onBack),
      AppRoute.profileSetup => AppTopBar.back(
        onPressed: onBack,
        center: setupProgress,
      ),
      // A saved card's header carries its 더보기; one opened again from a
      // list also leads back to it. So does a new card that could
      // not be made: back to its questions. A card being made, or just
      // made, has no way back.
      AppRoute.onboardingResult when resultWithoutHeader => null,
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
      // The searches carry the way back beside their search bar.
      AppRoute.tasteFitSearch || AppRoute.historySearch => null,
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
      AppRoute.savedDrinks => AppTopBar.back(
        onPressed: onBack,
        title: ProfileEditWords.savedDrinksRow,
      ),
      AppRoute.fitJudgments => AppTopBar.back(
        onPressed: onBack,
        title: fitJudgmentsTitle,
        actions: fitJudgmentsActions,
      ),
      AppRoute.myTaste => AppTopBar.back(
        onPressed: onBack,
        title: MyTasteWords.pageTitle,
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
