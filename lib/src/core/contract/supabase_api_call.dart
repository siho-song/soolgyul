import 'package:supabase_flutter/supabase_flutter.dart';

import 'api_call.dart';
import 'handoff_stub.dart' if (dart.library.js_interop) 'handoff_web.dart';

/// The contract's operations sent through Supabase: a database function by
/// PostgREST, an Edge Function by name. A refusal comes back as
/// [ApiFailure] with the server's code. An answer that arrives after another
/// account signed in is dropped, so one account's data never reaches the
/// next. Answers that are the same for every account skip that check.
ApiCall supabaseApiCall(
  SupabaseClient client,
) => (route, body, {query = const <String, String>{}}) async {
  if (keepHandoffAlive != null &&
      (route.name == 'taste-card-results/handoff' ||
          (route.name == 'taste-fit/visitor-search' &&
              body['action'] == 'repeat_click'))) {
    return keepHandoffAlive!(route, body);
  }
  final asker = client.auth.currentUser?.id;
  try {
    final answer = switch (route.kind) {
      ApiRouteKind.rpc => await client.rpc<Object?>(route.name, params: body),
      ApiRouteKind.function => (await client.functions.invoke(
        route.name,
        method: HttpMethod.values.byName(route.method.toLowerCase()),
        queryParameters: query.isEmpty ? null : query,
        // A read or a delete sends no body.
        body: route.method == 'GET' || route.method == 'DELETE' ? null : body,
      )).data,
    };
    if (!_sameForEveryAccount.contains(route.name) &&
        client.auth.currentUser?.id != asker) {
      throw StateError('the signed-in account changed');
    }
    return answer;
  } on PostgrestException catch (error) {
    throw ApiFailure(error.message);
  } on FunctionException catch (error) {
    final details = error.details;
    throw ApiFailure(
      switch (details) {
        {'error_code': final String code} => code,
        _ => null,
      },
      retryAt: switch (details) {
        {'retry_at': final String at} => DateTime.tryParse(at),
        _ => null,
      },
    );
  }
};

/// Routes whose answer does not depend on who asks: whether this app version
/// may go on.
const _sameForEveryAccount = {'soolgyul_get_app_gate'};

/// An upload address of the server's storage
/// (`/storage/v1/object/<bucket>/<path>`) sent the bytes through Supabase,
/// as the signed-in account. An upload that ends after another account
/// signed in fails.
ApiUpload supabaseApiUpload(SupabaseClient client) =>
    (url, bytes, {required contentType}) async {
      const storage = '/storage/v1/object/';
      final address = Uri.parse(url).path;
      if (!address.startsWith(storage)) {
        throw ArgumentError.value(url, 'url', 'not a storage address');
      }
      final [bucket, ...path] = address.substring(storage.length).split('/');
      final asker = client.auth.currentUser?.id;
      await client.storage
          .from(bucket)
          .uploadBinary(
            path.join('/'),
            bytes,
            fileOptions: FileOptions(contentType: contentType, upsert: true),
          );
      if (client.auth.currentUser?.id != asker) {
        throw StateError('the signed-in account changed');
      }
    };
