import 'package:flutter/material.dart';

import '../../../core/contract/api.g.dart' show Drink;
import '../../../design/app_tokens.dart';
import '../../../widgets/app_network_image.dart';
import '../../../widgets/drink_photo_placeholder.dart';

/// A bottle's photo on a round sand face.
class FriendDrinkPhoto extends StatelessWidget {
  const FriendDrinkPhoto({required this.drink, required this.size, super.key});

  final Drink drink;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(size / 10),
    decoration: BoxDecoration(
      color: AppColors.socialFace,
      borderRadius: BorderRadius.circular(AppRadii.md),
    ),
    child: switch (drink.photoUrl) {
      final url? => Image(
        image: ResizeImage.resizeIfNeeded(
          null,
          (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
          networkImageProvider(url),
        ),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const DrinkPhotoPlaceholder(),
      ),
      null => const DrinkPhotoPlaceholder(),
    },
  );
}
