import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/drink_photo_placeholder.dart';
import '../../../widgets/kept_text.dart';

/// One of the ways in the showcase plays: what is shot, and what it says.
enum ScanScene {
  menu('메뉴판을 찍으면', '적힌 술을 내 입맛에 맞는 순서로 알려 줘요.'),
  bottle('술병 라벨을 찍으면', '그 술이 나와 맞는지 바로 알려 줘요.'),
  album('장바구니 · SNS 캡처도', '앨범에서 올리면 담긴 술을 찾아 줘요.');

  const ScanScene(this.title, this.note);

  final String title;
  final String note;
}

/// The top of the home: a scan frame that plays the three ways to find a
/// drink by photo in turn (a menu shot, a bottle shot, a screenshot from
/// the album), a line sweeping down each as if it were being read, with
/// what each does under it. It only shows; the tiles under it open them.
class ScanShowcase extends StatefulWidget {
  const ScanShowcase({super.key});

  /// How long each scene stays, and how long its line takes to sweep.
  static const Duration sceneTime = Duration(seconds: 3);
  static const Duration sweepTime = Duration(seconds: 2);

  static const double frameHeight = 220;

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
    precacheImage(const AssetImage(_bottlePicture), context);
    precacheImage(const AssetImage(DrinkPhotoPlaceholder.asset), context);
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
        ClipRRect(
          key: const ValueKey<String>('home-scan-showcase'),
          borderRadius: BorderRadius.circular(AppRadii.largeCard),
          child: Container(
            height: ScanShowcase.frameHeight,
            color: AppColors.surfaceMuted,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                AnimatedSwitcher(
                  duration: AppDurations.standard,
                  child: KeyedSubtree(
                    key: ValueKey<ScanScene>(_scene),
                    // Large text shrinks a scene rather than spilling out.
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: FittedBox(
                        child: switch (_scene) {
                          ScanScene.menu => const _MenuScene(),
                          ScanScene.bottle => const _BottleScene(),
                          ScanScene.album => const _AlbumScene(),
                        },
                      ),
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.lg),
                  child: CustomPaint(painter: _CornersPainter()),
                ),
                _Sweep(key: ValueKey<ScanScene>(_scene)),
              ],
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

/// A drinks list in the hand style of a bar's menu: names and prices.
const List<(String, String)> _menuWhisky = <(String, String)>[
  ('발베니 더블우드 12년', '18,000'),
  ('글렌피딕 15년', '16,000'),
  ('맥캘란 12년 셰리', '22,000'),
];
const List<(String, String)> _menuWine = <(String, String)>[
  ('몬테스 알파 시라', '89,000'),
  ('닷사이 45', '120,000'),
];

/// A bar's menu card, held a little askew.
class _MenuScene extends StatelessWidget {
  const _MenuScene();

  @override
  Widget build(BuildContext context) {
    final line = AppTextStyles.labelSmall.copyWith(
      color: AppColors.textPrimary,
    );
    Widget section(String heading, List<(String, String)> rows) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          heading,
          style: AppTextStyles.labelSmall.copyWith(
            color: AppColors.actionPrimary,
            letterSpacing: 2,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        for (final (name, price) in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: line,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(price, style: line),
              ],
            ),
          ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Transform.rotate(
        angle: -.05,
        child: Container(
          width: 220,
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.surfaceCard,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: AppColors.textPrimary.withValues(alpha: .12),
                blurRadius: AppSpacing.md,
                offset: const Offset(0, AppSpacing.xs),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              section('WHISKY', _menuWhisky),
              const SizedBox(height: AppSpacing.sm),
              section('WINE · SAKE', _menuWine),
            ],
          ),
        ),
      ),
    );
  }
}

const String _bottlePicture = 'assets/images/home/first_record_bottle.webp';

/// A bottle, as the camera would frame it.
class _BottleScene extends StatelessWidget {
  const _BottleScene();

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: ScanShowcase.frameHeight - AppSpacing.xl * 2,
    // The photo's white ground takes the frame's colour.
    child: Image(
      image: AssetImage(_bottlePicture),
      fit: BoxFit.contain,
      color: AppColors.surfaceMuted,
      colorBlendMode: BlendMode.multiply,
    ),
  );
}

/// A shopping app's cart on a phone, with the album's upload mark.
class _AlbumScene extends StatelessWidget {
  const _AlbumScene();

  static const List<(String, String)> _rows = <(String, String)>[
    ('발베니 더블우드 12년', '98,000원'),
    ('글렌피딕 15년', '89,000원'),
    ('몬테스 알파 시라', '52,000원'),
  ];

  @override
  Widget build(BuildContext context) {
    final small = AppTextStyles.labelSmall.copyWith(
      color: AppColors.textPrimary,
    );
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Container(
            width: 196,
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: AppColors.surfaceCard,
              borderRadius: BorderRadius.circular(AppRadii.card),
              border: Border.all(
                color: AppColors.textPrimary,
                width: AppSpacing.xs,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text('장바구니', style: AppTextStyles.sectionTitleSm),
                const SizedBox(height: AppSpacing.xs),
                for (final (index, (name, price)) in _rows.indexed)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Row(
                      children: <Widget>[
                        Container(
                          width: AppSpacing.xxl,
                          height: AppSpacing.xxl,
                          padding: const EdgeInsets.all(AppSpacing.xxs),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceSoft,
                            borderRadius: BorderRadius.circular(AppRadii.sm),
                          ),
                          child: index == 0
                              ? const Image(
                                  image: AssetImage(_bottlePicture),
                                  fit: BoxFit.contain,
                                  color: AppColors.surfaceSoft,
                                  colorBlendMode: BlendMode.multiply,
                                )
                              : const DrinkPhotoPlaceholder(),
                        ),
                        const SizedBox(width: AppSpacing.s6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: small,
                              ),
                              Text(price, style: AppTextStyles.labelSmall),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Positioned(
            right: -AppSpacing.md,
            bottom: -AppSpacing.md,
            child: Container(
              width: AppSpacing.xxxl + AppSpacing.sm,
              height: AppSpacing.xxxl + AppSpacing.sm,
              decoration: const BoxDecoration(
                color: AppColors.actionPrimary,
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: AppIcon(
                  AppIconAsset.photoUpload,
                  size: AppSizes.iconMd,
                  color: AppColors.textOnPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
