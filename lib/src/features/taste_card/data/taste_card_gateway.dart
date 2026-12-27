import '../../../core/ad_campaign.dart';
import '../../../core/contract/api.g.dart'
    show
        DrinkIdentification,
        QuestionAnswer,
        RecordLook,
        SoolgyulApi,
        TasteCardOutcome;
import '../../../core/errors/connection_failure.dart';
import 'taste_card_result.dart';

export '../../../core/contract/api.g.dart'
    show DrinkIdentification, QuestionAnswer, RecordLook, TasteCardCategory;

enum TasteCardGatewayOperation {
  create,
  convert,
  detail,
  delete,
  answers,
  preview,
  revise,
}

class TasteCardGatewayException implements Exception, RewordedFailure {
  const TasteCardGatewayException(
    this.operation, {
    this.code,
    this.cause,
    this.retryAt,
  });

  final TasteCardGatewayOperation operation;
  final String? code;

  /// When a visitor past the limit may make a card again, as the server
  /// said; null when it did not say.
  final DateTime? retryAt;

  /// What the call failed with, when it was not a refusal with a [code].
  @override
  final Object? cause;

  @override
  String toString() =>
      'TasteCardGatewayException(${operation.name}, ${code ?? 'no code'})';
}

/// A card source that can also give back the copy the phone kept of a card
/// it loaded before; `null` when there is none.
abstract interface class KeepsCards {
  Future<TasteCardResult?> keptResult(String resultId);
}

/// Records the click, receipt and display of a web card, independently of sign-in.
abstract interface class CardHandoffGateway {
  Future<TasteCardResult> previewVisitorCard(TasteCardPendingConversion ticket);

  Future<void> recordHandoff(
    TasteCardPendingConversion ticket, {
    required String platform,
    required bool arrived,
    bool displayed = false,
  });
}

abstract interface class TasteCardGateway {
  bool get isAuthenticated;

  Future<TasteCardCreateOutcome> create(CreateTasteCardResultRequest request);

  Future<TasteCardResult> convert(AnonymousTasteCardConversionRequest request);

  Future<TasteCardResult> fetchOwnedResult(String resultId);

  /// Deletes the record behind the account's saved card [resultId]; the
  /// server recomputes the account's 네 글자 without it.
  Future<void> deleteOwnedResult(String resultId);
}

/// What one record's card is asked with.
class CreateTasteCardResultRequest {
  const CreateTasteCardResultRequest({
    required this.idempotencyKey,
    required this.questionnaireVersion,
    required this.alcoholIdentification,
    required this.answers,
    this.anonymousSessionId,
    this.look,
    this.palateAromas = const <String>[],
    this.finishAromas = const <String>[],
  });

  final String idempotencyKey;

  /// A visitor's session; null for a member.
  final String? anonymousSessionId;
  final String questionnaireVersion;
  final DrinkIdentification alcoholIdentification;
  final List<QuestionAnswer> answers;

  /// The colour and texture chosen with the answers: the server keeps them
  /// on the record's note in the same write as the card, and a visitor's go
  /// with the card to whoever claims it. Null for none.
  final RecordLook? look;

  /// The aromas picked on the palate and in the finish, in the order
  /// picked: kept on the record's note with the look, never read into the
  /// card. Empty ones are not sent, so a server that does not know them
  /// takes the request as before.
  final List<String> palateAromas;
  final List<String> finishAromas;

  /// Asks [api] for the card (contract createTasteCard), naming the
  /// visitor's [adVisit] when there is one.
  Future<TasteCardOutcome> sendTo(SoolgyulApi api, {AdVisit? adVisit}) =>
      api.createTasteCard(
        idempotencyKey: idempotencyKey,
        anonymousSessionId: anonymousSessionId,
        questionnaireVersion: questionnaireVersion,
        alcoholIdentification: alcoholIdentification,
        answers: answers,
        look: look,
        palateAromas: palateAromas.isEmpty ? null : palateAromas,
        finishAromas: finishAromas.isEmpty ? null : finishAromas,
        adCampaign: adVisit?.campaign,
        adSource: adVisit?.source,
        adMedium: adVisit?.medium,
        adContent: adVisit?.content,
      );
}

/// What moves a visitor's card to the member who signed in.
class AnonymousTasteCardConversionRequest {
  const AnonymousTasteCardConversionRequest({
    required this.anonymousSessionId,
    required this.resultId,
    required this.conversionToken,
    required this.idempotencyKey,
  });

  final String anonymousSessionId;
  final String resultId;
  final String conversionToken;
  final String idempotencyKey;
}
