/// The aroma question's menu as the server chose it for the drink: a few
/// plain headings over their chips in the order they are shown.
///
/// Every chip stores one dictionary key, so the stored answer and the server's
/// reading of it are the same whichever menu offered it. A chip holds no
/// name: it is drawn under the dictionary's word for its key ("사과" for
/// `apple`), which names the aroma alone, with no word of how it smelled:
/// whether it was sweet or sharp is the drinker's to say.
library;

/// One aroma as a chip draws it: the dictionary key its answer is stored
/// under and the picture that goes before its name.
class OnboardingAromaChip {
  const OnboardingAromaChip(this.key);

  /// The dictionary key the answer is stored under.
  final String key;

  /// The bundled picture of the aroma: `assets/icons/aromas/` holds one,
  /// named by its key, for every aroma a reader may pick.
  String get picture => 'assets/icons/aromas/$key.webp';
}

class OnboardingAromaGroup {
  const OnboardingAromaGroup({required this.title, required this.chips});

  final String title;
  final List<OnboardingAromaChip> chips;
}

class OnboardingAromaMenu {
  const OnboardingAromaMenu(this.groups);

  final List<OnboardingAromaGroup> groups;

  Iterable<String> get keys =>
      groups.expand((group) => group.chips).map((chip) => chip.key);
}
