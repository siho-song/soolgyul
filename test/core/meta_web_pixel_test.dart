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

  test('a web card is not a registration and QR or reopen is not a lead', () {
    final counts = _Counts();
    final meta = <String>[];
    final pixel = MetaWebPixel(counts, meta.add)
      ..screen('onboardingResult')
      ..event('card_created', <String, Object>{'record': 'first'})
      ..event('photo_find_left')
      ..event('app_link_opened');
    expect(meta, <String>['WebCardCreated']);
    pixel.event('web_store_tap');

    expect(meta, <String>['WebCardCreated', 'Lead']);
    expect(counts.screens, <String>['onboardingResult']);
    expect(counts.events, <String>[
      'card_created',
      'photo_find_left',
      'app_link_opened',
      'web_store_tap',
    ]);
    expect(pixel, isA<Analytics>());
  });

  test('outside the browser the counts are left as they are', () {
    final counts = _Counts();
    expect(MetaWebPixel.wrap(counts, counted: true), same(counts));
    expect(MetaWebPixel.wrap(counts, counted: false), same(counts));
  });
}
