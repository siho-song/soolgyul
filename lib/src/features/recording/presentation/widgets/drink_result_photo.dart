import '../../../../widgets/drink_photo_placeholder.dart';
import 'package:flutter/material.dart';
import '../../../../core/catalog/drink_type.dart';
import '../../../../design/app_tokens.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_network_image.dart';

/// Bottle photo for a catalog result; a product without one shows the
/// placeholder drawing in the same frame so the names stay aligned. A photo
/// still on its way shows the same drawing until it fades in.
class DrinkResultPhoto extends StatelessWidget {
  const DrinkResultPhoto({
    required this.url,
    required this.selected,
    this.size = listSize,
    super.key,
  }) : _tile = false,
       kind = null;

  /// The rounded square of a list card's row: the photo on a warm ground,
  /// or the picture of the drink's [kind] on that 주종's colour.
  const DrinkResultPhoto.tile({
    required this.url,
    required this.kind,
    super.key,
  }) : _tile = true,
       selected = false,
       size = listSize;

  static const double listSize = 56;

  /// The photo at [url] decoded no taller than a frame of [size]: the files
  /// are 512×640, far more than a list row shows. A list warming its first
  /// photos asks for this same image, so the row finds it already loaded.
  static ImageProvider imageFor(
    String url, {
    required double pixelRatio,
    double size = listSize,
  }) => ResizeImage.resizeIfNeeded(
    null,
    (size * pixelRatio).ceil(),
    url.startsWith(assetPrefix)
        ? AssetImage(url.substring(assetPrefix.length))
        : networkImageProvider(url),
  );

  /// An address starting with this names a picture bundled in the app (the
  /// friends' example note's bottle) instead of one to download.
  static const assetPrefix = 'asset:';

  final String? url;
  final bool selected;
  final double size;
  final DrinkType? kind;
  final bool _tile;

  @override
  Widget build(BuildContext context) {
    final placeholder = selected
        ? Center(
            child: AppIcon(
              AppIconAsset.check,
              size: size > listSize ? AppSizes.iconXxl : AppSizes.iconMd,
              color: AppColors.actionPrimaryStrong,
            ),
          )
        : switch (kind) {
            final kind? => _KindPicture(kind),
            null => const DrinkPhotoPlaceholder(),
          };
    return Container(
      width: size,
      height: size,
      padding: _tile ? null : const EdgeInsets.all(AppSpacing.xxs),
      clipBehavior: _tile ? Clip.antiAlias : Clip.none,
      decoration: _tile
          ? BoxDecoration(
              color: AppColors.photoGround,
              borderRadius: BorderRadius.circular(AppRadii.listPhoto),
            )
          : BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppRadii.sm),
              border: Border.all(color: AppColors.borderSubtle),
            ),
      child: url == null
          ? placeholder
          : Image(
              image: imageFor(
                url!,
                pixelRatio: MediaQuery.devicePixelRatioOf(context),
                size: size,
              ),
              fit: BoxFit.contain,
              // A photo on white takes the ground's colour, so no white box
              // stands on the tile.
              color: _tile ? AppColors.photoGround : null,
              colorBlendMode: _tile ? BlendMode.modulate : null,
              // A photo already in memory shows at once; one that has to
              // load trades places with the placeholder instead of popping
              // into an empty frame.
              frameBuilder: (_, photo, frame, wasSynchronouslyLoaded) =>
                  wasSynchronouslyLoaded
                  ? photo
                  : Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        AnimatedOpacity(
                          opacity: frame == null ? 1 : 0,
                          duration: AppDurations.standard,
                          child: placeholder,
                        ),
                        AnimatedOpacity(
                          opacity: frame == null ? 0 : 1,
                          duration: AppDurations.standard,
                          child: photo,
                        ),
                      ],
                    ),
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
  }
}

/// The picture of a 주종 on its colour, filling the tile.
class _KindPicture extends StatelessWidget {
  const _KindPicture(this.kind);

  final DrinkType kind;

  @override
  Widget build(BuildContext context) {
    final (ground, picture) = switch (kind) {
      DrinkType.wine => (AppColors.lineupWine, 'wine'),
      DrinkType.whisky => (AppColors.lineupWhisky, 'whisky'),
      DrinkType.sake => (AppColors.lineupSake, 'sake'),
      DrinkType.koreanTraditional => (
        AppColors.lineupTraditional,
        'traditional',
      ),
    };
    return ColoredBox(
      color: ground,
      child: Center(
        child: Image.asset(
          'assets/icons/drinks/$picture.webp',
          width: 44,
          height: 44,
          fit: BoxFit.contain,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}
