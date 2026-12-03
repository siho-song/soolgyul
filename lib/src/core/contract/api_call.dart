import 'dart:typed_data';

/// Where an operation of the contract goes: a database function or an Edge
/// Function, by name (a part of a function after a slash:
/// `taste-card-results/note`), and by which method.
class ApiRoute {
  const ApiRoute.rpc(this.name, this.method) : kind = ApiRouteKind.rpc;
  const ApiRoute.function(this.name, this.method)
    : kind = ApiRouteKind.function;

  final ApiRouteKind kind;
  final String name;
  final String method;
}

enum ApiRouteKind { rpc, function }

/// Sends one operation's body, and its [query] in the URL, and gives back
/// the decoded answer. The generated [SoolgyulApi] calls it; how it reaches
/// the server lives in one place ([supabaseApiCall]).
typedef ApiCall =
    Future<Object?> Function(
      ApiRoute route,
      Map<String, Object?> body, {
      Map<String, String> query,
    });

/// Sends [bytes] of [contentType] to an upload address an operation of the
/// contract handed out ([url], relative to the server's address), replacing
/// what was sent there before. How it reaches the server lives in one place
/// ([supabaseApiUpload]).
typedef ApiUpload =
    Future<void> Function(
      String url,
      Uint8List bytes, {
      required String contentType,
    });

/// A refusal from the server, by the code the contract lists for it.
class ApiFailure implements Exception {
  const ApiFailure(this.code, {this.retryAt});

  /// The contract's code, such as `record_not_found`; null when the call
  /// failed before the server answered.
  final String? code;

  /// When the refused call may be made again, as the server said (a
  /// visitor past the card limit); null when it did not say.
  final DateTime? retryAt;

  @override
  String toString() => 'ApiFailure($code)';
}

/// A field a patch sets: `ToSet(null)` clears it, leaving the field out
/// keeps it as it is.
class ToSet<T> {
  const ToSet(this.value);
  final T value;
}
