import '../../../core/catalog/drink_type.dart';
import '../../../core/contract/api.g.dart';
import '../../../core/format/abv.dart';

export '../../../core/contract/api.g.dart' show DrinkCategory;

/// The 주종 the app draws a category by.
extension DrinkCategoryType on DrinkCategory {
  /// Its 주종; null for a drink of none the app records.
  DrinkType? get type => switch (this) {
    DrinkCategory.redWine ||
    DrinkCategory.whiteWine ||
    DrinkCategory.sparklingWine => DrinkType.wine,
    DrinkCategory.whisky => DrinkType.whisky,
    DrinkCategory.sake => DrinkType.sake,
    DrinkCategory.koreanTraditional => DrinkType.koreanTraditional,
    DrinkCategory.other || DrinkCategory.unknown => null,
  };
}

/// Product facts that can influence option order without deciding what the
/// user actually experienced.
enum DrinkTrait {
  carbonation,
  sweetness,
  acidity,
  bitterness,
  astringency,
  fruitAroma,
  floralAroma,
  grainAroma,
  oakVanilla,
  smokeRoast,
  herbalAroma,
  alcoholPresence,
  warming,
  smoothTexture,
  lightBody,
  fullBody,
  overallIntensity,
}

/// `verifiedAbsent` is intentionally stronger than missing data. It should be
/// used only when a trait is known not to apply, rather than when it simply has
/// not been collected yet.
enum DrinkTraitEvidence { verifiedPresent, verifiedAbsent, unknown }

class CatalogDrink {
  /// The contract's [drink], its photo read against the server's address.
  factory CatalogDrink.of(Drink drink, SoolgyulApi api) =>
      CatalogDrink.fromDrink(drink, photoUrl: api.url(drink.photoUrl));

  /// The contract's [drink] with its photo address as given, or [photoUrl].
  factory CatalogDrink.fromDrink(Drink drink, {String? photoUrl}) =>
      CatalogDrink(
        id: drink.id,
        displayName: drink.name,
        nameEn: drink.nameEn,
        category: drink.category,
        categoryKey: drink.categoryKey,
        styleKey: drink.styleKey,
        styleLabel: drink.styleLabel,
        abvPercent: drink.abv?.toDouble(),
        photoUrl: photoUrl ?? drink.photoUrl,
        countryCode: drink.countryCode,
        region: drink.region,
      );

  const CatalogDrink({
    required this.id,
    required this.displayName,
    required this.category,
    this.categoryKey,
    this.styleKey,
    this.styleLabel,
    this.abvPercent,
    this.traitEvidence = const <DrinkTrait, DrinkTraitEvidence>{},
    this.nameEn,
    this.photoUrl,
    this.countryCode,
    this.region,
  });

  final String id;
  final String displayName;
  final String? nameEn;
  final String? photoUrl;

  /// ISO 3166-1 alpha-2 code of the producing country.
  final String? countryCode;

  /// Korean name of the product's region row ('꼬뜨 드 뉘'), as the search returns it.
  final String? region;
  final DrinkCategory category;

  /// The catalog's keys for the drink's 주종 and its kind within it
  /// (`wine`, `rose_wine`), as the server gave them; null on a drink that
  /// came without them. The gauge sheet is read by these.
  final String? categoryKey;
  final String? styleKey;
  final String? styleLabel;
  final double? abvPercent;
  final Map<DrinkTrait, DrinkTraitEvidence> traitEvidence;

  /// '11.5%' or '40%': whole numbers drop the decimal.
  String? get abvLabel {
    final abv = abvPercent;
    return abv == null ? null : formatAbv(abv);
  }

  DrinkTraitEvidence evidenceFor(DrinkTrait trait) {
    return traitEvidence[trait] ?? DrinkTraitEvidence.unknown;
  }
}

/// The catalog item the reader picked; every record points at one, whether
/// it came from the production catalog or a local test fixture.
class DrinkSelection {
  const DrinkSelection.catalogMatch(this.catalogDrink, {this.vintageYear});

  final CatalogDrink catalogDrink;

  /// The wine's year the member typed; null when it was left as NV.
  final int? vintageYear;

  /// The same drink with the year typed on the record screen.
  DrinkSelection withVintage(int? year) =>
      DrinkSelection.catalogMatch(catalogDrink, vintageYear: year);

  String get displayName => catalogDrink.displayName;

  String get catalogId => catalogDrink.id;

  DrinkCategory get category => catalogDrink.category;

  DrinkTraitEvidence evidenceFor(DrinkTrait trait) =>
      catalogDrink.evidenceFor(trait);
}
