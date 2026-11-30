import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/kept_text.dart';

/// One of the ways in the showcase plays: what is shot, and what it says.
enum ScanScene {
  menu(
    '메뉴판을 찍으면',
    '적힌 술을 내 입맛에 맞는 순서로 알려 줘요.',
    'assets/images/home/scan_menu.webp',
  ),
  bottle(
    '술병 라벨을 찍으면',
    '그 술이 나와 맞는지 바로 알려 줘요.',
    'assets/images/home/scan_bottle.webp',
  ),
  cart(
    '장바구니 캡처도',
    '앨범에서 올리면 담긴 술을 찾아 줘요.',
    'assets/images/home/scan_cart.webp',
    fromAlbum: true,
  ),
  photo(
    'SNS · 쇼핑몰 술 사진도',
    '앨범에서 올리면 사진 속 술을 찾아 줘요.',
    'assets/images/home/scan_photo.webp',
    fromAlbum: true,
  );

  const ScanScene(
    this.title,
    this.note,
    this.picture, {
    this.fromAlbum = false,
  });

  final String title;
  final String note;

  /// A real photo of what is shot, cut square.
  final String picture;

  /// Uploaded from the album rather than shot; the frame shows the upload
  /// mark.
  final bool fromAlbum;
}

/// The top of the home: a square scan frame that plays the ways to find a
/// drink by photo in turn on real photos (a menu shot, a bottle shot, a
/// cart and a drink photo from the album), a line sweeping down each as if
/// it were being read, with what each does under it. It only shows; the
/// tiles under it open them.
class ScanShowcase extends StatefulWidget {
  const ScanShowcase({super.key});

  /// How long each scene stays, and how long its line takes to sweep.
  static const Duration sceneTime = Duration(seconds: 3);
  static const Duration sweepTime = Duration(seconds: 2);

  /// The square frame's side, as a share of the page's width.
  static const double frameWidth = .55;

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
        FractionallySizedBox(
          // A little over half the width, in the middle.
          widthFactor: ScanShowcase.frameWidth,
          child: ClipRRect(
            key: const ValueKey<String>('home-scan-showcase'),
            borderRadius: BorderRadius.circular(AppRadii.largeCard),
            child: AspectRatio(
              aspectRatio: 1,
              child: ColoredBox(
                color: AppColors.surfaceMuted,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    AnimatedSwitcher(
                      duration: AppDurations.standard,
                      child: Image(
                        key: ValueKey<ScanScene>(_scene),
                        image: AssetImage(_scene.picture),
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: double.infinity,
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.all(AppSpacing.lg),
                      child: CustomPaint(painter: _CornersPainter()),
                    ),
                    _Sweep(key: ValueKey<ScanScene>(_scene)),
                    if (_scene.fromAlbum)
                      const Positioned(
                        right: AppSpacing.lg,
                        bottom: AppSpacing.lg,
                        child: _UploadMark(),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        AnimatedSwitcher(
          duration: AppDurations.standard,
          child: Column(
            key: ValueKey<ScanScene>(_scene),
            children: <Widget>[
              Text(
                _scene.title,
                textAlign: TextAlign.center,
                style: AppTextStyles.sectionTitle,
              ),
              const SizedBox(height: AppSpacing.xs),
              KeptText(
                _scene.note,
                textAlign: TextAlign.center,
                style: AppTextStyles.detail,
              ),
            ],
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

/// The line sweeping down the frame once a scene, as a reader would.
class _Sweep extends StatelessWidget {
  const _Sweep({super.key});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: 0, end: 1),
    duration: ScanShowcase.sweepTime,
    curve: Curves.easeInOut,
    builder: (context, travel, _) => LayoutBuilder(
      builder: (context, box) => Stack(
        children: <Widget>[
          Positioned(
            left: AppSpacing.lg,
            right: AppSpacing.lg,
            top: AppSpacing.lg + (box.maxHeight - AppSpacing.lg * 2) * travel,
            child: Opacity(
              // Fades out at the foot of the frame.
              opacity: travel < .9 ? 1 : (1 - travel) * 10,
              child: Container(
                height: AppSpacing.xxs,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadii.chip),
                  gradient: LinearGradient(
                    colors: <Color>[
                      AppColors.actionPrimary.withValues(alpha: 0),
                      AppColors.actionPrimary,
                      AppColors.actionPrimary.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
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

/// The album's upload mark, on the scenes picked from the album.
class _UploadMark extends StatelessWidget {
  const _UploadMark();

  @override
  Widget build(BuildContext context) => Container(
    width: AppSpacing.xxxl + AppSpacing.sm,
    height: AppSpacing.xxxl + AppSpacing.sm,
    decoration: BoxDecoration(
      color: AppColors.actionPrimary,
      shape: BoxShape.circle,
      boxShadow: <BoxShadow>[
        BoxShadow(
          color: AppColors.textPrimary.withValues(alpha: .2),
          blurRadius: AppSpacing.md,
          offset: const Offset(0, AppSpacing.xxs),
        ),
      ],
    ),
    child: const Center(
      child: AppIcon(
        AppIconAsset.photoUpload,
        size: AppSizes.iconMd,
        color: AppColors.textOnPrimary,
      ),
    ),
  );
}
