import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('Sentry')
external JSObject? get _browserSdk;

const _navigationLogger = 'iabjs://navigation_performance_logger_android';

/// Browser onerror events go through the JavaScript SDK's processors.
void configureBrowserErrorReporting() {
  final sdk = _browserSdk;
  if (sdk == null || !sdk.has('addEventProcessor')) return;
  sdk.callMethod<JSAny?>(
    'addEventProcessor'.toJS,
    _filterWebViewNavigationError.toJS,
  );
}

JSObject? _filterWebViewNavigationError(JSObject event) {
  if (event['exception']?.dartify() case {
    'values': [
      {
        'value': 'Error invoking postMessage: Java object is gone',
        'stacktrace': {'frames': final List<Object?> frames},
      },
    ],
  }) {
    // Keep events with any frame outside the host app's navigation logger.
    final onlyNavigationLogger = frames.every(
      (frame) =>
          frame is Map<Object?, Object?> &&
          frame['filename'] == _navigationLogger,
    );
    final callsHostBridge = frames.any(
      (frame) =>
          frame is Map<Object?, Object?> &&
          frame['function'] == 'sendDataToNative',
    );
    if (onlyNavigationLogger && callsHostBridge) return null;
  }
  return event;
}
