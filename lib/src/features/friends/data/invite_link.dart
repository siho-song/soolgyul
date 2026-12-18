/// The link a member sends of one bottle (`/share/#s=<token>`), carrying a
/// token the server made and never a member id. It is a page of the intro
/// site with its token after the `#`. The page opens the app by its own
/// scheme (`soolgyul://share?s=<token>`) where the phone hands the link to
/// the browser; on Android a fresh install gets the token as the Play install
/// referrer, and on iOS the page leaves the link on the clipboard for the
/// first launch. Friends are not made by links: any other path, `/friend/`
/// included, is not ours.
class InviteLinkKind {
  const InviteLinkKind(this.path, this._key);

  /// The intro site's page, `/share/`; the app's own link has it as its host.
  final String path;
  final String _key;

  String get _host => path.replaceAll('/', '');

  static const _scheme = 'soolgyul';

  Uri build(String baseUrl, String token) => Uri.parse(baseUrl).replace(
    path: path,
    fragment: Uri(queryParameters: {_key: token}).query,
  );

  /// The token in a link to the intro site at [baseUrl] or in the app's own
  /// link, or `null` for any other link.
  String? parse(Uri uri, {required String baseUrl}) {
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
  String? parseInstallReferrer(String? referrer) {
    if (referrer == null || referrer.isEmpty) return null;
    try {
      return _token(Uri.splitQueryString(referrer));
    } on ArgumentError {
      return null;
    } on FormatException {
      return null;
    }
  }

  String? _token(Map<String, String> query) {
    final token = query[_key];
    return token == null || token.isEmpty || token.length > 100 ? null : token;
  }
}

abstract final class InviteLinks {
  static const share = InviteLinkKind('/share/', 's');

  /// The token in a link opened in the app, or `null` for any other link.
  static String? parse(Uri uri, {required String baseUrl}) =>
      share.parse(uri, baseUrl: baseUrl);

  /// The token the Play install referrer carried, or `null`.
  static String? parseInstallReferrer(String? referrer) =>
      share.parseInstallReferrer(referrer);

  /// The first of our links in some [text] (the clipboard holds the words
  /// sent with a link as well), or `null`.
  static String? find(String? text, {required String baseUrl}) {
    if (text == null) return null;
    for (final match in RegExp(r'https?://\S+').allMatches(text)) {
      final uri = Uri.tryParse(match.group(0)!);
      final token = uri == null ? null : parse(uri, baseUrl: baseUrl);
      if (token != null) return token;
    }
    return null;
  }
}
