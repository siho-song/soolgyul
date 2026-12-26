import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/analytics.dart';
import 'package:soolgyul/src/core/meta_web_pixel.dart';

class _Counts implements Analytics {
  final screens = <String>[];
  final events = <String>[];

  @override
  void screen(String name) => screens.add(name);

  @override
  void event(String name, [Map<String, Object> details = const {}]) =>
      events.add(name);
}

void main() {
  test(
    'web steps reach GA without leaking screen names or changing Meta conversions',
    () {
      final counts = _Counts();
      final meta = <String>[];
      MetaWebPixel(counts, meta.add)
        ..screen('onboardingWelcome')
        ..screen('onboardingSearch')
        ..screen('onboardingQuestions')
        ..screen('onboardingQuestions_nose')
        ..screen('onboardingQuestions_palate')
        ..screen('onboardingQuestions_finish')
        ..screen('onboardingQuestions_review')
        ..screen('onboardingResult')
        ..screen('other');
      expect(counts.events, [
        'web_welcome',
        'web_drink_search',
        'web_drink_selected',
        'web_nose',
        'web_palate',
        'web_finish',
        'web_review',
      ]);
      expect(meta, isEmpty);
    },
  );

  test('a card made and the app link reach Meta by its standard names', () {
    final counts = _Counts();
    final meta = <String>[];
    final pixel = MetaWebPixel(counts, meta.add)
      ..screen('onboardingResult')
      ..event('card_created', <String, Object>{'record': 'first'})
      ..event('photo_find_left')
      ..event('app_link_opened');

    expect(meta, <String>['CompleteRegistration', 'Lead']);
    expect(counts.screens, <String>['onboardingResult']);
    expect(counts.events, <String>[
      'card_created',
      'photo_find_left',
      'app_link_opened',
    ]);
    expect(pixel, isA<Analytics>());
  });

  test('outside the browser the counts are left as they are', () {
    final counts = _Counts();
    expect(MetaWebPixel.wrap(counts, counted: true), same(counts));
    expect(MetaWebPixel.wrap(counts, counted: false), same(counts));
  });
}
