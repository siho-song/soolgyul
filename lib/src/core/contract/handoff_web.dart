import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../config/app_config.dart';
import 'api_call.dart';

/// Start on the tap itself so the browser can still open a Universal Link.
/// Keep the request alive when the current document unloads for the store.
ApiCall? get keepHandoffAlive => _send;

Future<Object?> _send(
  ApiRoute route,
  Map<String, Object?> body, {
  Map<String, String> query = const {},
}) async {
  const key = AppConfig.supabasePublishableKey;
  final url = Uri.parse(
    AppConfig.supabaseUrl,
  ).resolve('/functions/v1/${route.name}');
  final response = await web.window
      .fetch(
        url.toString().toJS,
        web.RequestInit(
          method: route.method,
          keepalive: true,
          headers: web.Headers()
            ..set('Content-Type', 'application/json')
            ..set('apikey', key)
            ..set('Authorization', 'Bearer $key'),
          body: jsonEncode(body).toJS,
        ),
      )
      .toDart;
  if (response.status == 204) return null;
  if (!response.ok) throw const ApiFailure(null);
  return jsonDecode((await response.text().toDart).toDart);
}
