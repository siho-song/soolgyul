import 'package:soolgyul/src/core/analytics.dart';

class HandoffAnalytics extends NoAnalytics {
  final events = <String>[];
  final parameters = <Map<String, Object>>[];

  @override
  void event(String name, [Map<String, Object> details = const {}]) {
    if (name.startsWith('web_ios_') || name.startsWith('ios_clip_')) {
      events.add(name);
      if (details.isNotEmpty) parameters.add(details);
    }
  }
}
