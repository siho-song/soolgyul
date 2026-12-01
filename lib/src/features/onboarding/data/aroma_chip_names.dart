import 'package:flutter/foundation.dart';

import '../adaptive/onboarding_aroma_menu.dart';

/// The aroma question's chip by the dictionary's name of its aroma (체리 →
/// the cherry chip), for a sheet that is given an aroma by its name alone and
/// draws its picture. Empty until the dictionary's words are read
/// ([nameAromaChips]).
final aromaChipByName = ValueNotifier<Map<String, OnboardingAromaChip>>(
  const {},
);

/// Names the chip of every aroma in [keys] by [nameOf], the dictionary's
/// word for an aroma's key.
void nameAromaChips(
  String? Function(String key) nameOf,
  Iterable<String> keys,
) {
  aromaChipByName.value = {
    for (final key in keys) ?nameOf(key): OnboardingAromaChip(key),
  };
}
