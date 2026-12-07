import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/taste_fit_badge.dart';

// An app already installed meets values the server added after it was
// built. They read as unknown, so the rest of the answer still shows.

void main() {
  test('a value the app was built without reads as unknown, and is never '
      'offered', () {
    expect(TasteFitBadge.fromWire('delighted'), TasteFitBadge.unknown);
    expect(TasteFitBadge.fromWire('star'), TasteFitBadge.star);
    expect(TasteFitBadge.known, isNot(contains(TasteFitBadge.unknown)));
    expect(AppGateState.fromWire('paused_for_a_sale'), AppGateState.unknown);
  });

  test('an answer holding a new badge and a new kind of drink still reads, '
      'the new ones drawn as nothing in particular', () {
    final answer = TasteFitAnswer.fromJson(<String, Object?>{
      'has_cards': true,
      'no_cards_note': null,
      'verdicts': <Object?>[
        <String, Object?>{
          'drink_id': 'a',
          'badge': 'delighted',
          'shown': true,
          'guessed': false,
          'rank': 0,
          'headline': '',
          'tags': <String>[],
          'sentence': '',
          'gauges': <Object?>[],
          'facts': <Object?>[
            <String, Object?>{
              'kind': 'cooper',
              'label': '오크통 장인',
              'description': null,
              'key': null,
            },
          ],
        },
      ],
    });
    final verdict = answer.verdicts.single;
    expect(verdict.badge, TasteFitBadge.unknown);
    expect(TasteFitRowBadge.labelOf(verdict.badge), isNull);
    expect(verdict.facts.single.kind, TasteFitFactKind.unknown);

    final drink = Drink.fromJson(<String, Object?>{
      'id': 'b',
      'name': '새 종류의 술',
      'name_en': null,
      'category': 'cider',
      'category_key': 'cider',
      'style_key': null,
      'style_label': null,
      'abv': null,
      'country_code': null,
      'region': null,
      'photo_url': null,
    });
    expect(drink.category, DrinkCategory.unknown);
    expect(drink.category.type, isNull);
  });
}
