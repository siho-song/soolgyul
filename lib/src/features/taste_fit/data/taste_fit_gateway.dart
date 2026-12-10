import '../../../core/catalog/drink_type.dart';
import '../../../core/errors/connection_failure.dart';
import 'fit_judgments.dart';
import 'taste_fit_verdict.dart';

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

/// One page of 저장한 술, each drink with its verdict now.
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
}

class TasteFitGatewayException implements Exception, RewordedFailure {
  const TasteFitGatewayException({this.code, this.cause});

  /// The function's `error_code` when it answered with one.
  final String? code;

  /// What the call failed with, when it was not a refusal with a [code].
  @override
  final Object? cause;
}
