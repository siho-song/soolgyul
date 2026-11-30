import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_network_image.dart';
import '../../../../widgets/drink_photo_placeholder.dart';
import '../../data/fit_judgments.dart';
import '../fit_judgments_screens.dart';

/// The home's scans side by side: one card each, the middle one whole and
/// its neighbours at the page's edges turned away from it, smaller and a
/// little shaded. A card shows the first drink's bottle standing out of its
/// top, the drink and how many more, and where and when it was scanned.
class FitJudgmentsCarousel extends StatefulWidget {
  const FitJudgmentsCarousel({
    required this.judgments,
    required this.onOpen,
    super.key,
  });

  final List<FitJudgment> judgments;
  final ValueChanged<FitJudgment> onOpen;

  /// How much of the screen's width one card takes.
  static const double pageFraction = .64;

  /// The bottle's height, and how far it stands out of the card's top.
  static const double bottleHeight = 168;
  static const double bottleOut = 36;

  @override
  State<FitJudgmentsCarousel> createState() => _FitJudgmentsCarouselState();
}

class _FitJudgmentsCarouselState extends State<FitJudgmentsCarousel> {
  final PageController _pages = PageController(
    viewportFraction: FitJudgmentsCarousel.pageFraction,
  );

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  /// Where the card at [index] is from the middle: below 0 to the left,
  /// above 0 to the right, kept within one card.
  double _offset(int index) {
    final page = _pages.hasClients && _pages.position.haveDimensions
        ? _pages.page ?? 0
        : _pages.initialPage.toDouble();
    return (index - page).clamp(-1.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    // The bottle, the name's two lines, the line under it and the room.
    final height =
        FitJudgmentsCarousel.bottleHeight +
        AppSpacing.md +
        scaler.scale(16) * 1.4 * 2 +
        AppSpacing.xs +
        scaler.scale(14) * 1.35 +
        AppSpacing.xl;
    return LayoutBuilder(
      builder: (context, constraints) {
        // The cards run from one edge of the screen to the other, past the
        // page's side room, so the neighbours show at the edges.
        final screen = MediaQuery.sizeOf(context).width;
        final width = math.max(screen, constraints.maxWidth);
        return SizedBox(
          height: height,
          child: OverflowBox(
            minWidth: width,
            maxWidth: width,
            child: PageView.builder(
              key: const ValueKey<String>('home-judgments-carousel'),
              controller: _pages,
              itemCount: widget.judgments.length,
              itemBuilder: (context, index) => AnimatedBuilder(
                animation: _pages,
                builder: (context, child) {
                  final offset = _offset(index);
                  final away = offset.abs();
                  // Smaller towards its inner edge, so it stays close to
                  // the middle card, and turned on its upright axis so its
                  // outer edge falls away.
                  return Transform.scale(
                    scale: 1 - .1 * away,
                    alignment: offset < 0
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Transform(
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, .0015)
                        ..rotateY(-offset * .45),
                      alignment: offset < 0
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: _ScanCard(
                        judgment: widget.judgments[index],
                        shade: .07 * away,
                        onTap: () => widget.onOpen(widget.judgments[index]),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ScanCard extends StatelessWidget {
  const _ScanCard({
    required this.judgment,
    required this.shade,
    required this.onTap,
  });

  final FitJudgment judgment;

  /// How much darker a card turned away is, 0 for the middle one.
  final double shade;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.largeCard);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s6),
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Positioned.fill(
            top: FitJudgmentsCarousel.bottleOut,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color.lerp(
                  AppColors.surfaceCard,
                  AppColors.textPrimary,
                  shade,
                ),
                borderRadius: radius,
              ),
            ),
          ),
          Positioned.fill(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: ValueKey<String>('fit-judgment-${judgment.id}'),
                onTap: onTap,
                customBorder: RoundedRectangleBorder(borderRadius: radius),
                child: Column(
                  children: <Widget>[
                    _Bottle(url: judgment.drinks.first.photoUrl),
                    const SizedBox(height: AppSpacing.md),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                      ),
                      child: Text(
                        fitJudgmentHeadline(judgment),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.cardTitle,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                      ),
                      child: Text(
                        fitJudgmentMeta(judgment),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.caption,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The first drink's bottle photo, large, standing out of the card's top.
class _Bottle extends StatelessWidget {
  const _Bottle({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    const height = FitJudgmentsCarousel.bottleHeight;
    final url = this.url;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: url == null
          ? const Center(child: DrinkPhotoPlaceholder())
          : Image(
              image: ResizeImage.resizeIfNeeded(
                null,
                (height * MediaQuery.devicePixelRatioOf(context)).ceil(),
                networkImageProvider(url),
              ),
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) =>
                  const Center(child: DrinkPhotoPlaceholder()),
            ),
    );
  }
}
