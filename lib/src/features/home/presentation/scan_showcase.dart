import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/kept_text.dart';
import '../../taste_fit/data/taste_fit_verdict.dart';
import '../../taste_fit/presentation/widgets/taste_fit_badge.dart';

/// One of the ways in the showcase plays: a real photo of what is shot,
/// cut square, what it does, and what it finds.
enum ScanScene {
  menu(
    'assets/images/home/scan_menu.webp',
    '메뉴판의 술을 내 입맛에 맞는 순서로 알려 줘요.',
    <(String, TasteFitBadge)>[
      ('글렌피딕 15년', TasteFitBadge.star),
      ('발베니 12년 더블우드', TasteFitBadge.neutral),
      ('탈리스커 10년', TasteFitBadge.caution),
    ],
  ),
  bottle(
    'assets/images/home/scan_bottle.webp',
    '술병 라벨만 찍어도 나와 맞는지 알려 줘요.',
    <(String, TasteFitBadge)>[('포지오 알라 과르디아', TasteFitBadge.star)],
  ),
  cart(
    'assets/images/home/scan_cart.webp',
    '장바구니 캡처를 올리면 담긴 술을 찾아 줘요.',
    <(String, TasteFitBadge)>[
      ('닷사이 준마이 다이긴죠 39', TasteFitBadge.star),
      ('쿠보타 만쥬', TasteFitBadge.neutral),
      ('츠루우메 나츠미캉', TasteFitBadge.unfamiliar),
    ],
  ),
  photo(
    'assets/images/home/scan_photo.webp',
    'SNS · 쇼핑몰의 술 사진에서도 술을 찾아 줘요.',
    <(String, TasteFitBadge)>[('비치 로제', TasteFitBadge.neutral)],
  );

  const ScanScene(this.picture, this.note, this.found);

  final String picture;
  final String note;

  /// The drinks the scan finds, best fit first, with how each fits.
  final List<(String, TasteFitBadge)> found;
}

/// The top of the home: a square scan frame that plays the ways to find a
/// drink by photo in turn on real photos (a menu shot, a bottle shot, a
/// cart and a drink photo from the album). A line sweeps down each as if it
/// were being read; then the photo steps aside to the left and what it found
/// comes in on the right, a row at a time, with its fit. What each does is
/// written under it. It only shows; the cards under it open them.
class ScanShowcase extends StatefulWidget {
  const ScanShowcase({super.key});

  /// How long each scene stays, and how long its play takes: the sweep,
  /// the photo stepping aside, the rows coming in. The rest is a pause on
  /// the found rows.
  static const Duration sceneTime = Duration(seconds: 5);
  static const Duration playTime = Duration(seconds: 4);

  /// The square photo's side as a share of the page's width, while it is
  /// read and once it has stepped aside.
  static const double frameWidth = .55;
  static const double asideWidth = .4;

  @override
  State<ScanShowcase> createState() => _ScanShowcaseState();
}

class _ScanShowcaseState extends State<ScanShowcase> {
  ScanScene _scene = ScanScene.values.first;
  late final Timer _turn;

  @override
  void initState() {
    super.initState();
    // A timer, not a repeating animation, so the page settles between
    // scenes.
    _turn = Timer.periodic(ScanShowcase.sceneTime, (_) {
      if (!mounted) return;
      setState(
        () => _scene =
            ScanScene.values[(_scene.index + 1) % ScanScene.values.length],
      );
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The scenes' pictures draw at once when their turn comes.
    for (final scene in ScanScene.values) {
      precacheImage(AssetImage(scene.picture), context);
    }
    for (final badge in TasteFitBadge.values) {
      if (TasteFitBadgeIcon.assetOf(badge) case final face?) {
        precacheImage(AssetImage(face), context);
      }
    }
  }

  @override
  void dispose() {
    _turn.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        LayoutBuilder(
          builder: (context, box) => _Stage(
            key: const ValueKey<String>('home-scan-showcase'),
            scene: _scene,
            width: box.maxWidth,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        AnimatedSwitcher(
          duration: AppDurations.standard,
          child: KeptText(
            _scene.note,
            key: ValueKey<ScanScene>(_scene),
            textAlign: TextAlign.center,
            style: AppTextStyles.detail,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            for (final scene in ScanScene.values)
              AnimatedContainer(
                duration: AppDurations.standard,
                margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
                width: scene == _scene ? AppSpacing.lg : AppSpacing.s6,
                height: AppSpacing.s6,
                decoration: BoxDecoration(
                  color: scene == _scene
                      ? AppColors.actionPrimary
                      : AppColors.borderStrong,
                  borderRadius: BorderRadius.circular(AppRadii.chip),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// One scene played once: the photo read by a sweeping line, then moved
/// to the left and shrunk while the found rows come in on the right.
class _Stage extends StatelessWidget {
  const _Stage({required this.scene, required this.width, super.key});

  final ScanScene scene;
  final double width;

  /// How far along [t] (0–1 of the play) a step from [start] to [end] is.
  static double _step(double t, double start, double end) =>
      ((t - start) / (end - start)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final big = width * ScanShowcase.frameWidth;
    final small = width * ScanShowcase.asideWidth;
    return SizedBox(
      height: big,
      // A new scene starts its play over.
      child: TweenAnimationBuilder<double>(
        key: ValueKey<ScanScene>(scene),
        tween: Tween<double>(begin: 0, end: 1),
        duration: ScanShowcase.playTime,
        builder: (context, t, _) {
          final sweep = Curves.easeInOut.transform(_step(t, 0, .4));
          final aside = Curves.easeInOutCubic.transform(_step(t, .45, .6));
          final side = big + (small - big) * aside;
          final left = (width - big) / 2 * (1 - aside);
          final panelLeft = small + AppSpacing.md;
          return Stack(
            children: <Widget>[
              Positioned(
                left: left,
                top: (big - side) / 2,
                width: side,
                height: side,
                child: _Photo(
                  scene: scene,
                  // The line is gone once the photo moves.
                  sweep: aside > 0 ? null : sweep,
                ),
              ),
              Positioned(
                left: panelLeft,
                top: 0,
                bottom: 0,
                width: width - panelLeft,
                child: Opacity(
                  opacity: aside,
                  child: _Found(
                    found: scene.found,
                    width: width - panelLeft,
                    shown: (index) =>
                        _step(t, .62 + index * .1, .72 + index * .1),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The scene's photo in its rounded frame, with the viewfinder corners and,
/// while it is read, the line at [sweep] (0 top, 1 bottom).
class _Photo extends StatelessWidget {
  const _Photo({required this.scene, required this.sweep});

  final ScanScene scene;
  final double? sweep;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(AppRadii.largeCard),
    child: ColoredBox(
      color: AppColors.surfaceMuted,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Image(image: AssetImage(scene.picture), fit: BoxFit.cover),
          const Padding(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: CustomPaint(painter: _CornersPainter()),
          ),
          if (sweep case final travel?)
            LayoutBuilder(
              builder: (context, box) => Stack(
                children: <Widget>[
                  Positioned(
                    left: AppSpacing.lg,
                    right: AppSpacing.lg,
                    top:
                        AppSpacing.lg +
                        (box.maxHeight - AppSpacing.lg * 2) * travel,
                    child: Opacity(
                      // Fades out at the foot of the frame.
                      opacity: travel < .9 ? 1 : (1 - travel) * 10,
                      // A white core in a brown glow, seen on dark and
                      // light photos alike.
                      child: Container(
                        height: AppSpacing.xs,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadii.chip),
                          gradient: LinearGradient(
                            colors: <Color>[
                              AppColors.surfaceCard.withValues(alpha: 0),
                              AppColors.surfaceCard,
                              AppColors.surfaceCard.withValues(alpha: 0),
                            ],
                          ),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: AppColors.actionPrimary.withValues(
                                alpha: .7,
                              ),
                              blurRadius: AppSpacing.md,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

/// What the scan found, a row each: the fit's face, the drink's name and
/// the fit in words. Each row slides up into place as [shown] reaches 1.
class _Found extends StatelessWidget {
  const _Found({required this.found, required this.width, required this.shown});

  final List<(String, TasteFitBadge)> found;
  final double width;
  final double Function(int index) shown;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    // Large text shrinks the rows rather than spilling out.
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (final (index, (name, badge)) in found.indexed)
              Opacity(
                opacity: shown(index),
                child: Transform.translate(
                  offset: Offset(0, AppSpacing.md * (1 - shown(index))),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.xs,
                    ),
                    child: Row(
                      children: <Widget>[
                        TasteFitBadgeIcon(badge, size: AppSizes.iconLg),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.labelSmall.copyWith(
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                TasteFitRowBadge.labelOf(badge) ?? '',
                                style: AppTextStyles.caption.copyWith(
                                  color: TasteFitColors.titleOf(badge),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// The four corners of a viewfinder, in the brand colour.
class _CornersPainter extends CustomPainter {
  const _CornersPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const arm = AppSpacing.xl;
    final paint = Paint()
      ..color = AppColors.actionPrimary
      ..strokeWidth = AppSpacing.xs - 1
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final w = size.width;
    final h = size.height;
    for (final (corner, dx, dy) in <(Offset, double, double)>[
      (Offset.zero, 1, 1),
      (Offset(w, 0), -1, 1),
      (Offset(0, h), 1, -1),
      (Offset(w, h), -1, -1),
    ]) {
      canvas
        ..drawLine(corner, corner + Offset(arm * dx, 0), paint)
        ..drawLine(corner, corner + Offset(0, arm * dy), paint);
    }
  }

  @override
  bool shouldRepaint(_CornersPainter oldDelegate) => false;
}
