import 'package:flutter/material.dart';

import '../../../../core/catalog/drink_type.dart';
import '../../../profile/data/drink_interest_catalog.dart';

/// The picture of a 주종.
class TasteKindPicture extends StatelessWidget {
  const TasteKindPicture({required this.kind, required this.size, super.key});

  final DrinkType kind;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    drinkInterestOptions.firstWhere((option) => option.value == kind).picture,
    width: size,
    height: size,
    fit: BoxFit.contain,
    excludeFromSemantics: true,
  );
}
