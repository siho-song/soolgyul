import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soolgyul/src/features/friends/data/install_clipboard.dart';

import '../support/handoff_analytics.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('soolgyul/install-link');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  for (final (status, event) in [
    ('not_fresh', 'ios_clip_not_fresh'),
    ('no_url', 'ios_clip_no_url'),
    ('check_error', 'ios_clip_check_error'),
    ('read_error', 'ios_clip_read_error'),
    ('empty', 'ios_clip_empty'),
    ('read', 'ios_clip_read'),
    ('throw', 'ios_clip_unavailable'),
    ('unexpected-private-value', 'ios_clip_unavailable'),
  ]) {
    test(
      'first clipboard check reports $status only once and without text',
      () async {
        SharedPreferences.setMockInitialValues({});
        const text = 'https://soolgyul.com/claim#t=sensitive';
        final calls = <String>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          if (status == 'throw') throw PlatformException(code: text);
          return {'status': status, 'text': text};
        });
        final analytics = HandoffAnalytics();
        final clipboard = InstallClipboard(analytics);
        expect(await clipboard.readOnce(), status == 'read' ? text : null);
        expect(await clipboard.readOnce(), isNull);
        expect(calls, ['clipboardText']);
        expect(analytics.events, ['ios_clip_check_started', event]);
        expect(analytics.parameters, isEmpty);
      },
    );
  }
}
