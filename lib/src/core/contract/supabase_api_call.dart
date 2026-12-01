import 'package:supabase_flutter/supabase_flutter.dart';

import 'api_call.dart';

/// The contract's operations sent through Supabase: a database function by
/// PostgREST, an Edge Function by name. A refusal comes back as
/// [ApiFailure] with the server's code. An answer that arrives after another
/// account signed in is dropped, so one account's data never reaches the
/// next.
ApiCall supabaseApiCall(
  SupabaseClient client,
) => (route, body, {query = const <String, String>{}}) async {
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
    if (client.auth.currentUser?.id != asker) {
      throw StateError('the signed-in account changed');
    }
    return answer;
  } on PostgrestException catch (error) {
    throw ApiFailure(error.message);
  } on FunctionException catch (error) {
    throw ApiFailure(switch (error.details) {
      {'error_code': final String code} => code,
      _ => null,
    });
  }
};
