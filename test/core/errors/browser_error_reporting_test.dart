@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app_start.dart';
import 'package:soolgyul/src/core/errors/browser_error_reporting_web.dart';

const logger = 'iabjs://navigation_performance_logger_android';

@JS('Sentry')
external JSObject? get browserSdk;

@JS('Sentry')
external set browserSdk(JSObject? value);

@JS('soolgyulDismissSplash')
external set dismissSplash(JSFunction? callback);

JSObject event(
  List<Map<String, String>> frames, {
  String message = 'Error invoking postMessage: Java object is gone',
}) =>
    {
          'exception': {
            'values': [
              {
                'value': message,
                'stacktrace': {'frames': frames},
              },
            ],
          },
        }.jsify()
        as JSObject;

void main() {
  late JSFunction processor;
  const bridge = {'filename': logger, 'function': 'sendDataToNative'};
  final existing = browserSdk;

  setUp(() {
    final fake = JSObject();
    fake['addEventProcessor'] = ((JSFunction fn) => processor = fn).toJS;
    browserSdk = fake;
    configureBrowserErrorReporting();
  });
  tearDown(() => browserSdk = existing);

  test('drops both bridge failures from the host navigation logger', () {
    for (final name in [
      'sendBeforeUnloadMessage',
      'sendJsBlockingTimeMessage',
    ]) {
      final input = event([
        {'filename': logger, 'function': name},
        bridge,
      ]);
      expect(processor.callAsFunction(null, input), isNull);
    }
  });

  test('keeps product errors and events with incomplete origin evidence', () {
    final events = [
      event([
        {'filename': '/main.dart.js', 'function': 'saveCard'},
        bridge,
      ]),
      event([bridge], message: 'Another failure'),
      event([]),
      event([
        {'filename': logger, 'function': 'other'},
      ]),
      JSObject(),
    ];
    for (final input in events) {
      expect(processor.callAsFunction(null, input), same(input));
    }
  });

  testWidgets('AppStart dismisses the browser splash directly', (tester) async {
    var dismissed = 0;
    dismissSplash = (() {
      dismissed++;
    }).toJS;
    addTearDown(() => dismissSplash = null);
    await tester.pumpWidget(AppStart(start: () async => const SizedBox()));
    await tester.pumpAndSettle();
    expect(dismissed, 1);
  });
}
