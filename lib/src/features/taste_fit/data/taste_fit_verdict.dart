import '../../../core/contract/api.g.dart';

export '../../../core/contract/api.g.dart'
    show
        TasteFitBadge,
        TasteFitFact,
        TasteFitFactKind,
        TasteFitGauge,
        TasteFitVerdict;

/// What the server answered of the drinks a screen asked about: whether the
/// reader has cards, what to say in place of a verdict when they have none,
/// and the verdict of every drink asked about so far.
class TasteFitResponse {
  const TasteFitResponse({
    required this.hasCards,
    required this.verdicts,
    this.noCardsNote,
  });

  /// The contract's answer, its verdicts by drink.
  factory TasteFitResponse.of(TasteFitAnswer answer) => TasteFitResponse(
    hasCards: answer.hasCards,
    noCardsNote: answer.noCardsNote,
    verdicts: Map<String, TasteFitVerdict>.unmodifiable(
      <String, TasteFitVerdict>{
        for (final verdict in answer.verdicts) verdict.drinkId: verdict,
      },
    ),
  );

  final bool hasCards;

  /// Said in place of a verdict while the reader has no card; null with one.
  final String? noCardsNote;
  final Map<String, TasteFitVerdict> verdicts;

  TasteFitVerdict? verdictFor(String drinkId) => verdicts[drinkId];

  /// This newer answer with the verdicts of [earlier] it did not ask about,
  /// for a list judged a page or a photo at a time.
  TasteFitResponse after(TasteFitResponse? earlier) => TasteFitResponse(
    hasCards: hasCards,
    noCardsNote: noCardsNote,
    verdicts: Map<String, TasteFitVerdict>.unmodifiable(
      <String, TasteFitVerdict>{...?earlier?.verdicts, ...verdicts},
    ),
  );
}
