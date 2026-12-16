/// The link a member's friend invitation travels as: the intro site's
/// `/friend/` page with the invitation's token after the `#` (`#f=<token>`).
/// The page opens the app by its own scheme (`soolgyul://friend?f=<token>`) where the phone hands the
/// link to the browser; on Android a fresh install gets the token as the
/// Play install referrer.
abstract final class FriendLink {
  static const path = '/friend/';
  static const _scheme = 'soolgyul';
  static const _host = 'friend';
  static const _key = 'f';

  static Uri build(String baseUrl, String token) => Uri.parse(baseUrl).replace(
    path: path,
    fragment: Uri(queryParameters: {_key: token}).query,
  );

  /// The token in a link to the intro site at [baseUrl] or in the app's own
  /// link, or `null` for any other link.
  static String? parse(Uri uri, {required String baseUrl}) {
    if (uri.scheme == _scheme) {
      return uri.host == _host ? _token(uri.queryParameters) : null;
    }
    final site = Uri.parse(baseUrl);
    final host = uri.host.toLowerCase();
    if (uri.scheme != site.scheme ||
        (host != site.host && host != 'www.${site.host}') ||
        (uri.path != path && '${uri.path}/' != path)) {
      return null;
    }
    return parseInstallReferrer(uri.fragment);
  }

  /// The token the Play store handed a fresh install (the link's part
  /// after the `#`), or `null`.
  static String? parseInstallReferrer(String? referrer) {
    if (referrer == null || referrer.isEmpty) return null;
    try {
      return _token(Uri.splitQueryString(referrer));
    } on ArgumentError {
      return null;
    } on FormatException {
      return null;
    }
  }

  static String? _token(Map<String, String> query) {
    final token = query[_key];
    return token == null || token.isEmpty || token.length > 100 ? null : token;
  }
}
