import 'package:flutter/foundation.dart';

import 'analytics.dart';
import 'meta_web_pixel_stub.dart'
    if (dart.library.js_interop) 'meta_web_pixel_web.dart'
    as browser;

/// Meta's pixel on the released web app, for the web's ads: the page
/// opening, a card made and the link to the app reach Meta from every
/// visitor. It hears the last two among the app's counts, which still
/// reach Google Analytics as they are.
class MetaWebPixel implements Analytics {
  @visibleForTesting
  MetaWebPixel(this._counts, this._track);

  /// The dataset the web's ads are measured with.
  static const pixelId = '2374901626415069';

  /// The counts as they are where no pixel runs: the phone app and every
  /// build that is not the released product.
  static Analytics wrap(Analytics counts, {required bool counted}) {
    if (!kIsWeb || !counted) return counts;
    browser.startPixel(pixelId);
    return MetaWebPixel(counts, browser.trackPixel);
  }

  /// The counts Meta hears, under Meta's standard event names.
  static const _metaEvents = <String, String>{
    'card_created': 'CompleteRegistration',
    'app_link_opened': 'Lead',
  };

  final Analytics _counts;
  final void Function(String event) _track;

  @override
  void screen(String name) {
    _counts.screen(name);
    // GA groups web screen views under the page title. Send fixed steps
    // separately to GA only, without search text, answers or card links.
    final step = switch (name) {
      'onboardingWelcome' => 'web_welcome',
      'onboardingSearch' => 'web_drink_search',
      'onboardingQuestions' => 'web_drink_selected',
      'onboardingQuestions_nose' => 'web_nose',
      'onboardingQuestions_palate' => 'web_palate',
      'onboardingQuestions_finish' => 'web_finish',
      'onboardingQuestions_review' => 'web_review',
      _ => null,
    };
    if (step != null) _counts.event(step);
  }

  @override
  void event(String name, [Map<String, Object> details = const {}]) {
    _counts.event(name, details);
    if (_metaEvents[name] case final metaEvent?) _track(metaEvent);
  }
}
