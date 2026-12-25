import 'package:flutter/widgets.dart';

import '../../adaptive/onboarding_aroma_menu.dart';

/// How wide the picture of a question's aroma chip is, at the normal text
/// size.
const aromaChipPictureSize = 20.0;

/// The picture that goes before an aroma's name, in a square [size] wide at
/// the normal text size. It grows with the reader's text size, as the name
/// beside it does.
class AromaPicture extends StatelessWidget {
  const AromaPicture(this.chip, {required this.size, super.key});

  /// The picture of [chip], or null for a name that is no chip's.
  static Widget? of(OnboardingAromaChip? chip, {required double size}) =>
      chip == null ? null : AromaPicture(chip, size: size);

  /// The picture of the aroma whose dictionary key is [aromaKey], or null
  /// for no key.
  static Widget? ofKey(String? aromaKey, {required double size}) =>
      aromaKey == null
      ? null
      : AromaPicture(OnboardingAromaChip(aromaKey), size: size);

  /// Brings the picture of [aromaKey] before it is drawn; one this build
  /// lacks is left to [build].
  static void warm(BuildContext context, String aromaKey) => precacheImage(
    AssetImage(OnboardingAromaChip(aromaKey).picture),
    context,
    onError: (_, _) {},
  ).ignore();

  final OnboardingAromaChip chip;
  final double size;

  @override
  Widget build(BuildContext context) {
    final side = MediaQuery.textScalerOf(context).scale(size);
    return Image.asset(
      chip.picture,
      width: side,
      height: side,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
      // An aroma the server offers before this build carries its picture
      // keeps its room, empty, and reports nothing.
      errorBuilder: (context, error, stackTrace) =>
          SizedBox(width: side, height: side),
    );
  }
}
