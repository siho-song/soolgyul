import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Meta's base code, as Events Manager gives it, with the automatic
/// configuration (button clicks and page metadata) turned off: only the
/// page view and the events the app names are sent.
void startPixel(String pixelId) {
  final script = web.HTMLScriptElement()
    ..text =
        "!function(f,b,e,v,n,t,s){if(f.fbq)return;n=f.fbq=function(){"
        "n.callMethod?n.callMethod.apply(n,arguments):n.queue.push(arguments)};"
        "if(!f._fbq)f._fbq=n;n.push=n;n.loaded=!0;n.version='2.0';n.queue=[];"
        "t=b.createElement(e);t.async=!0;t.src=v;"
        "s=b.getElementsByTagName(e)[0];s.parentNode.insertBefore(t,s)}"
        "(window,document,'script',"
        "'https://connect.facebook.net/en_US/fbevents.js');"
        "fbq('set','autoConfig',false,'$pixelId');"
        "fbq('init','$pixelId');"
        "fbq('track','PageView');";
  web.document.head?.append(script);
}

@JS('fbq')
external void _fbq(String command, String event);

/// A lost event is dropped, as a lost count is.
void trackPixel(String event) {
  try {
    _fbq(event == 'WebCardCreated' ? 'trackCustom' : 'track', event);
  } catch (_) {}
}
