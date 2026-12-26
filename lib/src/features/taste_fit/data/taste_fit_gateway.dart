import '../../../core/catalog/drink_type.dart';
import '../../../core/contract/api.g.dart' show PriceBand;
import '../../../core/errors/connection_failure.dart';
import 'fit_judgments.dart';
import 'taste_fit_verdict.dart';

export '../../../core/contract/api.g.dart' show PriceBand;
export 'fit_judgments.dart' show FitListRowView;

/// Drinks each with its verdict, in the order the server gives them, and
/// whether the member has a card to judge by.
class FitRowsView {
  const FitRowsView({
    required this.rows,
    required this.hasCards,
    this.noCardsNote,
  });

  final List<FitListRowView> rows;
  final bool hasCards;

  /// Said in place of a verdict while the member has no card.
  final String? noCardsNote;
}

/// One page of a name search, each drink with its verdict.
class FitSearchPage extends FitRowsView {
  const FitSearchPage({
    required super.rows,
    required super.hasCards,
    super.noCardsNote,
    this.note,
    this.hasMore = false,
  });

  /// The line the server says to show with the page; null for none.
  final String? note;
  final bool hasMore;
}

/// One page of 내 술 저장고, each drink with its verdict now.
class SavedFitPage extends FitRowsView {
  const SavedFitPage({
    required super.rows,
    required super.hasCards,
    required this.total,
    super.noCardsNote,
  });

  /// The saved drinks of the 주종 asked for, on every page.
  final int total;
}

/// One of the home's 인기 라인업 as its card shows it: well-known bottles
/// of a 주종, which open as a list judged against the member's taste.
class LineupCard {
  const LineupCard({
    required this.key,
    required this.kind,
    required this.note,
    required this.count,
    required this.photos,
  });

  /// What the list is asked for by.
  final String key;
  final DrinkType kind;

  /// What the bottles are, under the 주종's name.
  final String note;

  /// How many bottles the list has.
  final int count;

  /// The photos of its first bottles, in their order.
  final List<String> photos;
}

/// A 인기 술 list as its page shows it, of one price band or of every band:
/// the bottles judged from the member's records of their own kind, best fit
/// first, and those guessed from other kinds. Every bottle of the list is
/// in one of the two.
class LineupFitView extends FitRowsView {
  const LineupFitView({
    required this.kind,
    required this.note,
    required super.rows,
    required super.hasCards,
    super.noCardsNote,
    this.guessRows = const <FitListRowView>[],
    this.bands = const <PriceBand>[],
    this.band,
  });

  /// The 주종, or null for one this app does not know.
  final DrinkType? kind;
  final String note;
  final List<FitListRowView> guessRows;

  /// The bands the list may be narrowed to, cheapest first and 상관없어요
  /// last; empty for a list without bands.
  final List<PriceBand> bands;

  /// The band the rows are of (any for every band); null when the server
  /// did not say.
  final String? band;
}

/// What a web visitor is shown under the card just made: the price bands
/// they may pick, and with one picked the bottles of its popular list that
/// fit their one record best.
class VisitorRankingView {
  const VisitorRankingView({
    required this.bands,
    this.kind,
    this.openingBand,
    this.band,
    this.rows = const <FitListRowView>[],
  });

  /// Cheapest first, 상관없어요 last; empty for a 주종 without lists.
  final List<PriceBand> bands;

  /// The card's 주종 key.
  final String? kind;

  /// The band the ranking opens on, one of [bands]; null without bands.
  final String? openingBand;

  /// The band [rows] are of; null when none was asked.
  final String? band;

  /// The best fitting bottles, best first.
  final List<FitListRowView> rows;
}

/// A fit source that remembers the lists it last read for the first
/// screens (the home's 인기 라인업, the search's 자주 찾는 술 across every
/// 주종), so they draw at once instead of after asking again.
abstract interface class RemembersLineups {
  /// What the last read answered in this run; `null` before any.
  List<LineupCard>? get rememberedLineups;

  /// What the phone kept of the last read for the signed-in account, which
  /// is also remembered from then on; `null` when there is none.
  Future<List<LineupCard>?> keptLineups();

  /// The search's 자주 찾는 술 across every 주종 as last read; `null` before.
  FitRowsView? get rememberedSuggested;

  /// Forgets what the signed-out account read.
  void forget();
}

typedef VisitorSearchView = ({bool withSearch, FitListRowView? result});
typedef VisitorSearchAsk =
    Future<VisitorSearchView> Function(String action, {String? drinkId});

abstract interface class VisitorSearchGateway {
  Future<VisitorSearchView> visitorSearch({
    required String resultId,
    required String sessionId,
    required String ticket,
    required bool withSearch,
    required String action,
    String? drinkId,
  });
}

abstract interface class TasteFitGateway {
  /// Judges catalog drinks, a whole list in one call, against the
  /// signed-in reader's cards. Fails as a whole when any of them could not
  /// be judged.
  Future<TasteFitResponse> judge(List<String> productIds);

  /// One page of the drinks a typed name finds, in the search's order, of
  /// the 주종 [kind] or of every 주종.
  Future<FitSearchPage> search(String query, {int offset = 0, DrinkType? kind});

  /// The 자주 찾는 술 the member is shown before anything is typed, of the
  /// 주종 [kind] or across every 주종.
  Future<FitRowsView> suggested({DrinkType? kind});

  /// One page of the member's saved drinks, newest first, of the 주종
  /// [kind] (its key) or all.
  Future<SavedFitPage> saved({int offset = 0, String? kind});

  /// The 인기 라인업 the home shows as cards, in the order shown.
  Future<List<LineupCard>> lineups();

  /// The lineup a card names by [key], every bottle of the price band
  /// [band] (null: every band) with its verdict.
  Future<LineupFitView> lineup(String key, {String? band});

  /// A web visitor's bands, and with [band] its ranking, for the card
  /// [resultId] that their session [sessionId] made, proved by the card's
  /// conversion [ticket]. No sign-in.
  Future<VisitorRankingView> visitorRanking({
    required String resultId,
    required String sessionId,
    required String ticket,
    DrinkType? kind,
    String? band,
  });
}

class TasteFitGatewayException implements Exception, RewordedFailure {
  const TasteFitGatewayException({this.code, this.cause});

  /// The function's `error_code` when it answered with one.
  final String? code;

  /// What the call failed with, when it was not a refusal with a [code].
  @override
  final Object? cause;
}
