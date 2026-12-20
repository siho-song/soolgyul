import 'taste_card_result.dart';

/// Where the app opens once a web card is in: the 인기 술 of the 주종
/// [kind] (its key) at the price band [band], as the visitor's ranking
/// showed them on the web.
typedef TasteCardClaimRanking = ({String kind, String band});

/// A web card's ticket, with the ranking the visitor left for the app from;
/// null when they left from elsewhere.
typedef TasteCardClaim = ({
  TasteCardPendingConversion ticket,
  TasteCardClaimRanking? ranking,
});

/// The ticket a card made on the web travels with into the app: the
/// result's pending conversion written into a link on the intro site.
///
/// A phone with the app opens the link in the app. Without the app the
/// link's page sends the visitor to the store, and the fresh install still
/// gets the ticket: on Android as the Play install referrer, on an iPhone
/// from the clipboard, where the web copied the link. The app claims the ticket for the account once signed in.
///
/// The ticket is the whole right to the card, so it rides after the `#`:
/// that part of an address is never sent to the site's server, its logs or
/// the next page.
abstract final class TasteCardClaimLink {
  static const path = '/claim';

  static Uri build(
    String baseUrl,
    TasteCardPendingConversion ticket, {
    TasteCardClaimRanking? ranking,
  }) => Uri.parse(baseUrl).replace(
    path: path,
    fragment: Uri(
      queryParameters: <String, String>{
        ..._query(ticket),
        if (ranking != null) ...<String, String>{
          'k': ranking.kind,
          'b': ranking.band,
        },
      },
    ).query,
  );

  /// The claim in a link to the intro site at [baseUrl], or `null` for any
  /// other link. A link with the app's own scheme or to another host is not
  /// a claim, whatever it carries: any page could write one.
  static TasteCardClaim? parse(Uri uri, {required String baseUrl}) {
    final site = Uri.parse(baseUrl);
    final host = uri.host.toLowerCase();
    if (uri.scheme != site.scheme ||
        (host != site.host && host != 'www.${site.host}') ||
        (uri.path != path && uri.path != '$path/')) {
      return null;
    }
    return parseInstallReferrer(uri.fragment);
  }

  /// The first claim link in some [text] (the clipboard of a fresh iPhone
  /// install, where the web left it), or `null`.
  static TasteCardClaim? find(String? text, {required String baseUrl}) {
    if (text == null) return null;
    for (final match in RegExp(r'https?://\S+').allMatches(text)) {
      final uri = Uri.tryParse(match.group(0)!);
      final claim = uri == null ? null : parse(uri, baseUrl: baseUrl);
      if (claim != null) return claim;
    }
    return null;
  }

  /// The claim the Play store handed a fresh install (the link's part
  /// after the `#`), or `null`.
  static TasteCardClaim? parseInstallReferrer(String? referrer) {
    if (referrer == null || referrer.isEmpty) return null;
    try {
      final query = Uri.splitQueryString(referrer);
      final ticket = _fromQuery(query);
      if (ticket == null) return null;
      final kind = query['k'];
      final band = query['b'];
      return (
        ticket: ticket,
        ranking: kind == null || kind.isEmpty || band == null || band.isEmpty
            ? null
            : (kind: kind, band: band),
      );
    } on ArgumentError {
      return null;
    } on FormatException {
      return null;
    }
  }

  static Map<String, String> _query(TasteCardPendingConversion ticket) =>
      <String, String>{
        's': ticket.anonymousSessionId,
        'r': ticket.resultId,
        'n': ticket.snapshotRef,
        't': ticket.conversionToken,
      };

  static TasteCardPendingConversion? _fromQuery(Map<String, String> query) {
    final session = query['s'];
    final result = query['r'];
    final snapshot = query['n'];
    final token = query['t'];
    if (session == null ||
        session.isEmpty ||
        result == null ||
        result.isEmpty ||
        snapshot == null ||
        snapshot.isEmpty ||
        token == null ||
        token.isEmpty) {
      return null;
    }
    return TasteCardPendingConversion(
      anonymousSessionId: session,
      resultId: result,
      snapshotRef: snapshot,
      conversionToken: token,
    );
  }
}

/// A web card's own page on the web app, for another screen: the computer
/// shows it as a code, and the phone that scans it opens the same card
/// with the same ticket, to take it into the app from there. The ticket
/// rides after the `#`, never sent to a server; the result's snapshot is
/// left out to keep the code small, the server answers it.
abstract final class TasteCardVisitorLink {
  static const path = '/card';

  static Uri build(String webOrigin, TasteCardPendingConversion ticket) =>
      Uri.parse(webOrigin).replace(
        path: path,
        fragment: Uri(
          queryParameters: <String, String>{
            's': ticket.anonymousSessionId,
            'r': ticket.resultId,
            't': ticket.conversionToken,
          },
        ).query,
      );

  /// The card's ticket in a web app address, or `null` for any other.
  static ({String sessionId, String resultId, String token})? parse(Uri uri) {
    if (uri.path != path && uri.path != '$path/') return null;
    try {
      final query = Uri.splitQueryString(uri.fragment);
      final (session, result, token) = (query['s'], query['r'], query['t']);
      if (session == null || session.isEmpty) return null;
      if (result == null || result.isEmpty) return null;
      if (token == null || token.isEmpty) return null;
      return (sessionId: session, resultId: result, token: token);
    } on FormatException {
      return null;
    }
  }
}
