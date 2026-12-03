import '../../../core/catalog/drink_type.dart';

/// A 주종 as the interest pickers draw it: its name and its picture.
class DrinkInterestOption {
  const DrinkInterestOption(this.value, this.picture);

  final DrinkType value;

  /// The bundled picture of the drink, cut from the user's icon pack.
  final String picture;

  String get wireKey => value.key;
  String get label => value.label;
}

DrinkInterestOption _optionOf(DrinkType type) => DrinkInterestOption(
  type,
  'assets/icons/drinks/${switch (type) {
    DrinkType.wine => 'wine',
    DrinkType.whisky => 'whisky',
    DrinkType.sake => 'sake',
    DrinkType.koreanTraditional => 'traditional',
  }}.webp',
);

/// Every 주종 a member can be interested in, in the one order the app lists
/// them (core/catalog/drink_type.dart).
final drinkInterestOptions = <DrinkInterestOption>[
  for (final type in DrinkType.values) _optionOf(type),
];
