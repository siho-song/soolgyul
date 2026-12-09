import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/kept_text.dart';
import '../../taste_fit/data/taste_fit_verdict.dart';
import '../../taste_fit/presentation/widgets/taste_fit_badge.dart';

/// One of the ways in the showcase plays: a real photo of what is shot,
/// cut square, what it does, and the drink it finds there, as its detail
/// would show it. The kinds are the drinks' own: from the catalog, or for
/// the two bottles not in it, from the maker's listing and the label.
enum ScanScene {
  menu(
    'assets/images/home/scan_menu.webp',
    '메뉴판의 술들을 내 취향에 맞는 순으로',
    ScanPick(
      name: '글렌피딕 15년',
      badge: TasteFitBadge.star,
      headline: '딱 맞는 PICK',
      kind: '싱글 몰트 위스키',
    ),
  ),
  bottle(
    'assets/images/home/scan_bottle.webp',
    '술들의 라벨만 찍어도 내 취향에 맞는 순으로',
    ScanPick(
      name: '포지오 알라 과르디아',
      badge: TasteFitBadge.neutral,
      headline: '무난한 PICK',
      kind: '레드 와인 · 토스카나',
    ),
  ),
  cart(
    'assets/images/home/scan_cart.webp',
    '앱 장바구니 캡처를 올리면 내 취향에 맞는 순으로',
    ScanPick(
      name: '닷사이 39',
      badge: TasteFitBadge.star,
      headline: '딱 맞는 PICK',
      kind: '준마이 다이긴죠 · 야마구치',
    ),
  ),
  photo(
    'assets/images/home/scan_photo.webp',
    '추천 받은 술 사진들에서도 내 취향에 맞는 순으로',
    ScanPick(
      name: '비치 로제',
      badge: TasteFitBadge.unfamiliar,
      headline: '낯선 PICK',
      kind: '로제 와인 · 코트 드 프로방스',
    ),
  );

  const ScanScene(this.picture, this.note, this.pick);

  final String picture;
  final String note;
  final ScanPick pick;
}

/// The drink a scene finds: its name, how it fits, and what kind it is.
class ScanPick {
  const ScanPick({
    required this.name,
    required this.badge,
    required this.headline,
    required this.kind,
  });

  final String name;
  final TasteFitBadge badge;
  final String headline;
  final String kind;
}

/// The top of the home: a square scan frame that plays the ways to find a
/// drink by photo in turn on real photos (a menu shot, a bottle shot, a
/// cart and a drink photo from the album). A line sweeps down each as if it
/// were being read; then the photo steps aside to the left and a white card
/// floats in on the right with the drink it found, a line at a time: how it
/// fits, its name, its kind and its strength. What each does is
/// written under it, in a room as tall as the longest of the four, so
/// nothing under it moves as the scenes turn. It only shows; the cards
/// under it open them. A swipe brings the next or the last scene at once.
/// With reduced motion a scene shows whole, its card already in, and
/// stays until it is swiped.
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
  Timer? _turn;

  /// Whether the phone asks for reduced motion; `null` before it is read.
  bool? _still;

  /// Turns to the next scene every [ScanShowcase.sceneTime], from now. A
  /// timer, not a repeating animation, so the page settles between scenes.
  /// None with reduced motion.
  void _startTurning() {
    _turn?.cancel();
    _turn = (_still ?? false)
        ? null
        : Timer.periodic(ScanShowcase.sceneTime, (_) {
            if (mounted) _go(1);
          });
  }

  /// Brings the scene [step] places on, or back, from the one shown.
  void _go(int step) {
    final count = ScanScene.values.length;
    setState(() => _scene = ScanScene.values[(_scene.index + step) % count]);
  }

  void _swiped(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity == 0) return;
    _go(velocity < 0 ? 1 : -1);
    _startTurning();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (still != _still) {
      _still = still;
      _startTurning();
    }
    // The scenes' pictures draw at once when their turn comes.
    for (final scene in ScanScene.values) {
      precacheImage(AssetImage(scene.picture), context);
    }
    for (final badge in TasteFitBadge.known) {
      if (TasteFitBadgeIcon.assetOf(badge) case final face?) {
        precacheImage(AssetImage(face), context);
      }
    }
  }

  @override
  void dispose() {
    _turn?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = _still ?? false;
    final change = still ? Duration.zero : AppDurations.standard;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragEnd: _swiped,
          child: LayoutBuilder(
            builder: (context, box) => _Stage(
              key: const ValueKey<String>('home-scan-showcase'),
              scene: _scene,
              width: box.maxWidth,
              still: still,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        // Every note is laid out, the others unseen, so the room is as
        // tall as the longest wherever it breaks.
        Stack(
          alignment: Alignment.topCenter,
          children: <Widget>[
            for (final scene in ScanScene.values)
              ExcludeSemantics(
                child: Visibility.maintain(visible: false, child: _note(scene)),
              ),
            AnimatedSwitcher(
              key: const ValueKey<String>('home-scan-note'),
              duration: change,
              child: _note(_scene),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            for (final scene in ScanScene.values)
              AnimatedContainer(
                duration: change,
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

  Widget _note(ScanScene scene) => KeptText(
    scene.note,
    key: ValueKey<ScanScene>(scene),
    textAlign: TextAlign.center,
    style: AppTextStyles.detail,
  );
}

/// One scene played once: the photo read by a sweeping line, then moved
/// to the left and shrunk while the found rows come in on the right. When
/// [still], the scene is drawn as its play ends, with nothing moving.
class _Stage extends StatelessWidget {
  const _Stage({
    required this.scene,
    required this.width,
    required this.still,
    super.key,
  });

  final ScanScene scene;
  final double width;
  final bool still;

  /// How far along [t] (0–1 of the play) a step from [start] to [end] is.
  static double _step(double t, double start, double end) =>
      ((t - start) / (end - start)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final big = width * ScanShowcase.frameWidth;
    final small = width * ScanShowcase.asideWidth;
    Widget at(double t) {
      final sweep = Curves.easeInOut.transform(_step(t, 0, .4));
      final aside = Curves.easeInOutCubic.transform(_step(t, .45, .6));
      final side = big + (small - big) * aside;
      final left = (width - big) / 2 * (1 - aside);
      // Clear of the stack's top right, with room before the card.
      final panelLeft = small + AppSpacing.md + AppSpacing.xl;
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
              child: _PickCard(
                pick: scene.pick,
                width: width - panelLeft,
                shown: (line) => _step(t, .6 + line * .07, .7 + line * .07),
              ),
            ),
          ),
        ],
      );
    }

    return SizedBox(
      height: big,
      child: still
          ? at(1)
          // A new scene starts its play over.
          : TweenAnimationBuilder<double>(
              key: ValueKey<ScanScene>(scene),
              tween: Tween<double>(begin: 0, end: 1),
              duration: ScanShowcase.playTime,
              builder: (context, t, _) => at(t),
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
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    clipBehavior: Clip.none,
    children: <Widget>[
      // Two more photos under it, peeking out at the top right, as a
      // camera stacks the shots taken.
      for (final (shift, shade) in const <(double, Color)>[
        (AppSpacing.md, AppColors.surfaceMuted),
        (AppSpacing.s6, AppColors.surfaceCard),
      ])
        Transform.translate(
          offset: Offset(shift, -shift),
          child: _UnderPhoto(shade: shade),
        ),
      _top(),
    ],
  );

  Widget _top() => ClipRRect(
    borderRadius: BorderRadius.circular(AppRadii.largeCard),
    child: ColoredBox(
      color: AppColors.surfaceMuted,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Image(image: AssetImage(scene.picture), fit: BoxFit.cover),
          const Padding(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: CustomPaint(painter: ScanCornersPainter()),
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

/// A blank photo under the top one, in [shade], with a thin line round it.
class _UnderPhoto extends StatelessWidget {
  const _UnderPhoto({required this.shade});

  final Color shade;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: shade,
      borderRadius: BorderRadius.circular(AppRadii.largeCard),
      border: Border.all(color: AppColors.borderStrong),
    ),
  );
}

/// The drink the scan found, on a white card with a thin line round it:
/// the fit's words and face, the name and the kind. Each line
/// slides up into place as [shown] for it reaches 1.
class _PickCard extends StatelessWidget {
  const _PickCard({
    required this.pick,
    required this.width,
    required this.shown,
  });

  final ScanPick pick;
  final double width;
  final double Function(int line) shown;

  @override
  Widget build(BuildContext context) {
    final lines = <Widget>[
      Row(
        children: <Widget>[
          Flexible(
            child: Text(
              pick.headline,
              style: AppTextStyles.cardTitle.copyWith(
                color: TasteFitColors.titleOf(pick.badge),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          TasteFitBadgeIcon(pick.badge, size: AppSizes.iconLg),
        ],
      ),
      KeptText(
        pick.name,
        style: AppTextStyles.sectionAction.copyWith(
          color: AppColors.textPrimary,
        ),
      ),
      KeptText(
        pick.kind,
        style: AppTextStyles.labelSmall.copyWith(
          color: AppColors.textSecondary,
        ),
      ),
    ];
    return Align(
      alignment: Alignment.centerLeft,
      // Large text shrinks the card rather than spilling out.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Container(
          width: width,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
          ),
          // On the page paper, held by a line that reads at a glance.
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(color: AppColors.illustrationLine),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final (index, line) in lines.indexed)
                Opacity(
                  opacity: shown(index),
                  child: Transform.translate(
                    offset: Offset(0, AppSpacing.sm * (1 - shown(index))),
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: index == 0 ? 0 : AppSpacing.xxs,
                      ),
                      child: line,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The four corners of a viewfinder, in the brand colour. The first-record
/// invite's label shot draws them too.
class ScanCornersPainter extends CustomPainter {
  const ScanCornersPainter();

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
  bool shouldRepaint(ScanCornersPainter oldDelegate) => false;
}
