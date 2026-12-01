import 'package:supabase_flutter/supabase_flutter.dart';

import 'api_call.dart';

/// The contract's operations sent through Supabase: a database function by
/// PostgREST, an Edge Function by name. A refusal comes back as
/// [ApiFailure] with the server's code.
ApiCall supabaseApiCall(SupabaseClient client) => (route, body) async {
  try {
    return switch (route.kind) {
      ApiRouteKind.rpc => await client.rpc<Object?>(route.name, params: body),
      ApiRouteKind.function => (await client.functions.invoke(
        route.name,
        body: body,
      )).data,
    };
  } on PostgrestException catch (error) {
    throw ApiFailure(error.message);
  } on FunctionException catch (error) {
    throw ApiFailure(switch (error.details) {
      {'error_code': final String code} => code,
      _ => null,
    });
  }
};
