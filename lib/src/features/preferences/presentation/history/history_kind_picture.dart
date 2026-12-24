import 'package:flutter/material.dart';

import '../../../../core/catalog/drink_type.dart';
import '../../../../design/app_tokens.dart';
import '../../../../widgets/drink_photo_placeholder.dart';
import '../../../profile/data/drink_interest_catalog.dart';

/// The light colour a record's kind is drawn on.
Color historyKindSurface(DrinkType? type) => switch (type) {
  DrinkType.wine => AppColors.lineupWine,
  DrinkType.whisky => AppColors.lineupWhisky,
  DrinkType.sake => AppColors.lineupSake,
  DrinkType.koreanTraditional => AppColors.lineupTraditional,
  null => AppColors.warmSandSoft,
};

/// The bottle picture of a record's kind, or the app's photo placeholder
/// for a kind it does not know.
class HistoryKindPicture extends StatelessWidget {
  const HistoryKindPicture({required this.type, required this.size, super.key});

  final DrinkType? type;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    type == null
        ? DrinkPhotoPlaceholder.asset
        : drinkInterestOptions
              .firstWhere((option) => option.value == type)
              .picture,
    width: size,
    height: size,
    fit: BoxFit.contain,
    excludeFromSemantics: true,
  );
}
