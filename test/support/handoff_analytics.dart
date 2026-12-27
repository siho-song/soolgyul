import 'package:soolgyul/src/core/analytics.dart';

class HandoffAnalytics extends NoAnalytics {
  int startTaps = 0;
  int storeTaps = 0;
  final events = <String>[];
  final parameters = <Map<String, Object>>[];

  @override
  void event(String name, [Map<String, Object> details = const {}]) {
    if (name == 'web_start_tap') startTaps++;
    if (name == 'web_store_tap') storeTaps++;
    if (name.startsWith('android_referrer_') ||
        name.startsWith('web_card_') ||
        name.startsWith('web_ios_') ||
        name.startsWith('ios_clip_')) {
      events.add(name);
      if (details.isNotEmpty) parameters.add(details);
    }
  }
}
