import 'package:flutter/material.dart';

import '../../../../core/format/dates.dart';
import '../../../../widgets/app_network_image.dart';
import '../../../../design/app_tokens.dart';
import '../../../../widgets/app_icon.dart';
import '../../../catalog/data/catalog_drink.dart';
import '../../../../widgets/drink_photo_placeholder.dart';
import '../../data/fit_judgments.dart';

/// The home's scans side by side: one card each, the middle one whole and
/// its neighbours peeking in at the page's edges, a little smaller and
/// lower. A card shows the first drink's photo on a round plate standing
/// out of its top, the drink's name, and where, when and how many.
class FitJudgmentsCarousel extends StatefulWidget {
  const FitJudgmentsCarousel({
    required this.judgments,
    required this.onOpen,
    super.key,
  });

  final List<FitJudgment> judgments;
  final ValueChanged<FitJudgment> onOpen;

  /// How much of the page's width one card takes.
  static const double pageFraction = .6;

  /// The plate's width, and how far it stands out of the card's top.
  static const double plateSize = 150;
  static const double plateOut = 30;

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

  /// How far the card at [index] is from the middle, 0 to 1.
  double _away(int index) {
    final page = _pages.hasClients && _pages.position.haveDimensions
        ? _pages.page ?? 0
        : _pages.initialPage.toDouble();
    return (page - index).abs().clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    // The plate, the name's two lines, the three marks and their words.
    final height =
        FitJudgmentsCarousel.plateSize +
        AppSpacing.md +
        scaler.scale(17) * 1.35 * 2 +
        AppSpacing.lg +
        AppSizes.iconMd +
        AppSpacing.xs +
        scaler.scale(13) * 1.35 +
        AppSpacing.xl;
    return LayoutBuilder(
      builder: (context, constraints) {
        // The cards run from one edge of the screen to the other, past the
        // page's side room, so the neighbours peek in at the edges.
        final screen = MediaQuery.sizeOf(context).width;
        final width = screen > constraints.maxWidth
            ? screen
            : constraints.maxWidth;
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
                  final away = _away(index);
                  return Transform.translate(
                    offset: Offset(0, AppSpacing.md * away),
                    child: Transform.scale(
                      scale: 1 - .08 * away,
                      alignment: Alignment.topCenter,
                      child: child,
                    ),
                  );
                },
                child: _ScanCard(
                  judgment: widget.judgments[index],
                  onTap: () => widget.onOpen(widget.judgments[index]),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// `11.30`: the month and day of a scan.
String fitJudgmentDay(FitJudgment judgment) =>
    formatDotDate(judgment.judgedAt).substring(5);

/// `3병`
String fitJudgmentCount(FitJudgment judgment) => '${judgment.drinks.length}병';

class _ScanCard extends StatelessWidget {
  const _ScanCard({required this.judgment, required this.onTap});

  final FitJudgment judgment;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.largeCard);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Positioned.fill(
            top: FitJudgmentsCarousel.plateOut,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: radius,
                boxShadow: const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x0F2A2320),
                    blurRadius: 18,
                    offset: Offset(0, 6),
                  ),
                ],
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
                    _Plate(drink: judgment.drinks.first),
                    const SizedBox(height: AppSpacing.md),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                      ),
                      child: Text(
                        judgment.drinks.first.displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 17,
                          height: 1.35,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.sm,
                        0,
                        AppSpacing.sm,
                        AppSpacing.xl,
                      ),
                      child: Row(
                        children: <Widget>[
                          _Mark(
                            icon: judgment.source == FitJudgmentSource.album
                                ? AppIconAsset.photoUpload
                                : AppIconAsset.camera,
                            color: AppColors.preferencePrimary,
                            text: judgment.source.label,
                          ),
                          _Mark(
                            icon: AppIconAsset.calendar,
                            color: AppDataColors.whisky,
                            text: fitJudgmentDay(judgment),
                          ),
                          _Mark(
                            icon: AppIconAsset.wine,
                            color: AppColors.homeLetterWine,
                            text: fitJudgmentCount(judgment),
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
    );
  }
}

/// The first drink's photo on a round white plate.
class _Plate extends StatelessWidget {
  const _Plate({required this.drink});

  final CatalogDrink drink;

  @override
  Widget build(BuildContext context) {
    const size = FitJudgmentsCarousel.plateSize;
    final url = drink.photoUrl;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: const BoxDecoration(
        color: AppColors.surfaceCard,
        shape: BoxShape.circle,
        border: Border.fromBorderSide(
          BorderSide(color: AppColors.borderSubtle),
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Color(0x1A2A2320),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: url == null
          ? const DrinkPhotoPlaceholder()
          : Image(
              image: ResizeImage.resizeIfNeeded(
                null,
                (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
                networkImageProvider(url),
              ),
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const DrinkPhotoPlaceholder(),
            ),
    );
  }
}

/// One of a card's three marks: a coloured icon over its word.
class _Mark extends StatelessWidget {
  const _Mark({required this.icon, required this.color, required this.text});

  final AppIconAsset icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AppIcon(icon, size: AppSizes.iconMd, color: color),
        const SizedBox(height: AppSpacing.xs),
        Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13,
            height: 1.35,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    ),
  );
}
