import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../design/app_layout.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_page_indicator.dart';
import '../../../widgets/business_info_footer.dart';

/// One slide of the first onboarding page: two lines over a phone showing
/// the app's own screen, and on a slide that has one a short note under the
/// title.
@immutable
class OnboardingPreviewSlide {
  const OnboardingPreviewSlide({
    required this.lead,
    required this.title,
    required this.asset,
    this.note,
  });

  final String lead;
  final String title;
  final String asset;
  final String? note;
}

/// The first onboarding page: what the app gives, shown on its own screens
/// slide by slide, and the start button under every slide, so the visitor
/// can start without swiping through. The slides move on by themselves;
/// a touch starts the wait again.
class OnboardingWelcomeScreen extends StatefulWidget {
  const OnboardingWelcomeScreen({
    required this.onStart,
    required this.showBusinessInfo,
    this.onReopenCard,
    super.key,
  });

  final VoidCallback onStart;
  final bool showBusinessInfo;

  /// Opens the card the visitor made within the day again, from a button
  /// under 시작하기; `null` when there is none.
  final VoidCallback? onReopenCard;

  static const slides = <OnboardingPreviewSlide>[
    OnboardingPreviewSlide(
      lead: '사기 전에 검색 한 번',
      title: '이 술, 나한테 맞을까?',
      note: '기준이 될 술 1병만 알려주면\n살 술이 맞을지 바로 확인해 드릴게요',
      asset: 'assets/images/onboarding/onboarding_preview_search.webp',
    ),
    OnboardingPreviewSlide(
      lead: '뭘 마실지 고민될 때',
      title: '앱 장바구니, 캡처 사진을 올리면\n내 입에 잘 맞는 순서대로',
      asset: 'assets/images/onboarding/onboarding_preview_cart.webp',
    ),
    OnboardingPreviewSlide(
      lead: '이 술, 나랑 맞을까?',
      title: '메뉴판이나 라벨을 찍으면\n내 입에 잘 맞는 순서대로',
      asset: 'assets/images/onboarding/onboarding_preview_menu.webp',
    ),
    OnboardingPreviewSlide(
      lead: '마신 술을 기록하면',
      title: '좋았던 점, 아쉬웠던 점의 이유까지',
      asset: 'assets/images/onboarding/onboarding_preview_card.webp',
    ),
    OnboardingPreviewSlide(
      lead: '어려운 술 용어, 검색할 필요 없이',
      title: '모르는 단어만 톡 눌러서 확인',
      asset: 'assets/images/onboarding/onboarding_preview_term.webp',
    ),
    OnboardingPreviewSlide(
      lead: '결과 카드와 함께 완성되는 테이스팅 노트',
      title: '그날의 디테일만 더해 한 잔의 기억으로',
      asset: 'assets/images/onboarding/onboarding_preview_note.webp',
    ),
  ];

  /// Below this the page scrolls instead of shrinking the phone further.
  static const minimumHeight = 520.0;

  /// How long a slide stays before the next one comes by itself.
  static const slideInterval = Duration(seconds: 4);

  @override
  State<OnboardingWelcomeScreen> createState() =>
      _OnboardingWelcomeScreenState();
}

class _OnboardingWelcomeScreenState extends State<OnboardingWelcomeScreen> {
  final _pageController = PageController();
  Timer? _nextSlide;
  var _page = 0;

  /// Whether the phone asks for reduced motion; `null` before it is read.
  /// Then the slides stay until swiped, as the home's first-record invite
  /// does.
  bool? _still;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (still == _still) return;
    _still = still;
    _waitForNextSlide();
  }

  @override
  void dispose() {
    _nextSlide?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  /// Waits a slide's time, from now, before the next.
  void _waitForNextSlide() {
    _nextSlide?.cancel();
    if (_still ?? false) return;
    _nextSlide = Timer(OnboardingWelcomeScreen.slideInterval, _showNextSlide);
  }

  /// After the last slide the first comes again.
  void _showNextSlide() {
    if (!mounted || !_pageController.hasClients) return;
    final next = (_page + 1) % OnboardingWelcomeScreen.slides.length;
    _pageController.animateToPage(
      next,
      duration: AppDurations.slow,
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    const slides = OnboardingWelcomeScreen.slides;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!AppLayout.isViewportReady(constraints)) {
          return const SizedBox.shrink();
        }
        final layout = AppScreenLayout.fromConstraints(constraints);
        final padding = layout.horizontalPadding;
        return SingleChildScrollView(
          key: const ValueKey<String>('onboarding-page-scroll'),
          child: SizedBox(
            height: math.max(
              constraints.maxHeight,
              OnboardingWelcomeScreen.minimumHeight,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SizedBox(height: AppSpacing.lg),
                AppPageIndicator(count: slides.length, activeIndex: _page),
                const SizedBox(height: AppSpacing.xl),
                Expanded(
                  child: Listener(
                    onPointerDown: (_) => _waitForNextSlide(),
                    child: PageView.builder(
                      key: const ValueKey<String>('onboarding-welcome-slides'),
                      controller: _pageController,
                      itemCount: slides.length,
                      onPageChanged: (page) {
                        setState(() => _page = page);
                        _waitForNextSlide();
                      },
                      itemBuilder: (context, index) =>
                          _PreviewSlide(slide: slides[index], padding: padding),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    padding,
                    AppSpacing.lg,
                    padding,
                    AppSpacing.xxl,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      AppButton(
                        key: const ValueKey<String>('onboarding-welcome-start'),
                        label: '시작하기',
                        size: AppButtonSize.prominent,
                        onPressed: widget.onStart,
                      ),
                      if (widget.onReopenCard case final reopen?) ...<Widget>[
                        const SizedBox(height: AppSpacing.xs),
                        AppButton(
                          key: const ValueKey<String>(
                            'onboarding-welcome-reopen-card',
                          ),
                          label: '만든 카드 다시 보기',
                          variant: AppButtonVariant.tertiary,
                          size: AppButtonSize.popup,
                          onPressed: reopen,
                        ),
                      ],
                      if (widget.showBusinessInfo) ...const <Widget>[
                        SizedBox(height: AppSpacing.xl),
                        BusinessInfoFooter(),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The lead, the title (a long title breaks where its text says) and the
/// note when there is one, each shrunk to fit the width, then the phone
/// filling the room left, top-aligned so its faded foot sits on the button.
class _PreviewSlide extends StatelessWidget {
  const _PreviewSlide({required this.slide, required this.padding});

  final OnboardingPreviewSlide slide;
  final double padding;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Padding(
        padding: EdgeInsets.symmetric(horizontal: padding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(slide.lead, style: AppTextStyles.onboardingBody),
            ),
            const SizedBox(height: AppSpacing.xs),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                slide.title,
                style: AppTextStyles.onboardingTitle,
                textAlign: TextAlign.center,
              ),
            ),
            if (slide.note case final note?) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  note,
                  style: AppTextStyles.onboardingBody,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.xxl),
      Expanded(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: padding),
          child: Image.asset(
            slide.asset,
            key: ValueKey<String>('onboarding-welcome-image:${slide.asset}'),
            fit: BoxFit.contain,
            alignment: Alignment.topCenter,
            filterQuality: FilterQuality.medium,
            excludeFromSemantics: true,
          ),
        ),
      ),
    ],
  );
}
