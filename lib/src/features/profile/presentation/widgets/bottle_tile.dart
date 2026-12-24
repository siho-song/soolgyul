import 'package:flutter/material.dart';

import '../../../../core/catalog/drink_type.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_card.dart';
import '../../../../widgets/drink_photo_placeholder.dart';
import '../../../../widgets/kept_text.dart';
import '../../../recording/presentation/widgets/drink_result_photo.dart';

/// A kept bottle's photo at 4:5 on a warm ground; without one, the picture
/// of its 주종 on that 주종's colour.
class BottleTile extends StatelessWidget {
  const BottleTile({required this.url, required this.kind, super.key});

  final String? url;
  final DrinkType? kind;

  static const width = 56.0;
  static const height = 70.0;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(AppRadii.md),
    child: SizedBox(
      width: width,
      height: height,
      child: switch (url) {
        final url? => ColoredBox(
          color: AppColors.socialBottleStrip,
          child: Image(
            image: DrinkResultPhoto.imageFor(
              url,
              pixelRatio: MediaQuery.devicePixelRatioOf(context),
              size: height,
            ),
            fit: BoxFit.contain,
            // A photo on white takes the ground's colour: no box shows.
            color: AppColors.socialBottleStrip,
            colorBlendMode: BlendMode.modulate,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => _drawing(),
          ),
        ),
        null => _drawing(),
      },
    ),
  );

  Widget _drawing() {
    final (picture, ground) = switch (kind) {
      DrinkType.wine => ('wine', AppColors.lineupWine),
      DrinkType.whisky => ('whisky', AppColors.lineupWhisky),
      DrinkType.sake => ('sake', AppColors.lineupSake),
      DrinkType.koreanTraditional => (
        'traditional',
        AppColors.lineupTraditional,
      ),
      null => (null, AppColors.socialBottleStrip),
    };
    return ColoredBox(
      color: ground,
      child: picture == null
          ? const DrinkPhotoPlaceholder()
          : Center(
              child: Image.asset(
                'assets/icons/drinks/$picture.webp',
                width: 34,
                height: 34,
                excludeFromSemantics: true,
              ),
            ),
    );
  }
}

/// A kept bottle in an [AppCard]: its photo, its name with [lines] under it,
/// and [trailing] at the end.
class BottleRow extends StatelessWidget {
  const BottleRow({
    required this.name,
    required this.photoUrl,
    required this.kind,
    required this.lines,
    required this.trailing,
    required this.onTap,
    super.key,
  });

  final String name;
  final String? photoUrl;
  final DrinkType? kind;
  final List<Widget> lines;
  final Widget trailing;
  final VoidCallback onTap;

  static const nameStyle = AppTextStyles.feedBottleName;
  static const lineStyle = AppTextStyles.drinkListFacts;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      // What stands at the end has a tap target wider than its mark.
      padding: const EdgeInsets.fromLTRB(
        AppCard.inset,
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
      ),
      child: Row(
        children: <Widget>[
          BottleTile(url: photoUrl, kind: kind),
          const SizedBox(width: AppSpacing.s14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                KeptText(name, style: nameStyle),
                ...lines,
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          trailing,
        ],
      ),
    ),
  );
}
