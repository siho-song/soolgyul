import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Hears every answer of the server for one refusal: a session that began
/// before the account's deletion was asked for on another phone. The server
/// refuses each call of such a session, and [refused] tells of it, so the
/// app can sign out and say why instead of showing what it read as gone.
class RefusedSessionWatch extends http.BaseClient {
  RefusedSessionWatch(this._inner);

  final http.Client _inner;
  final _refused = StreamController<void>.broadcast();

  /// The code the server refuses such a session with.
  static const code = 'account_deletion_requested';

  /// Once for each refused call.
  Stream<void> get refused => _refused.stream;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _inner.send(request);
    // The database refuses with 403; the account's own server function,
    // which passes the code on, with 409. Nothing else is read.
    if (response.statusCode != 403 && response.statusCode != 409) {
      return response;
    }
    final body = await response.stream.toBytes();
    if (utf8.decode(body, allowMalformed: true).contains(code)) {
      _refused.add(null);
    }
    return http.StreamedResponse(
      http.ByteStream.fromBytes(body),
      response.statusCode,
      contentLength: body.length,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  @override
  void close() {
    unawaited(_refused.close());
    _inner.close();
  }
}
