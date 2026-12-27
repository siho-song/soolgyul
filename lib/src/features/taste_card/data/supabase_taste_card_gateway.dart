import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/ad_campaign.dart';
import '../../../config/app_config.dart';
import '../../../core/contract/api.g.dart' as wire;
import '../../../core/saved_views.dart';
import 'taste_card_answers_gateway.dart';
import 'taste_card_result.dart';
import 'taste_card_gateway.dart';
import 'taste_card_note_view_data.dart';
import 'taste_card_wire.dart';

/// The cards through the contract's createTasteCard, convertTasteCard,
/// getTasteCard, getTasteCardAnswers, previewTasteCardNote,
/// reviseTasteCard and deleteTasteCard.
class SupabaseTasteCardGateway
    implements
        TasteCardGateway,
        KeepsCards,
        TasteCardAnswersGateway,
        CardHandoffGateway {
  const SupabaseTasteCardGateway(
    this._client,
    this._api, {
    this.saved,
    this.adVisit,
  });

  final SupabaseClient _client;
  final wire.SoolgyulApi _api;

  /// Where opened cards are kept for the next time they are opened; `null`
  /// keeps none.
  final SavedViews? saved;

  /// Last tagged web visit. Sent only with an anonymous card while fresh.
  final AdVisit? adVisit;

  /// The cards opened most recently stay on the phone.
  static const _cardsKept = 60;

  static String _savedName(String resultId) => 'card-${resultId.toLowerCase()}';

  @override
  Future<TasteCardResult?> keptResult(String resultId) async {
    final copy = await saved?.read(_savedName(resultId));
    if (copy == null) return null;
    try {
      return TasteCardWire.result(
        wire.TasteCard.fromJson(copy as Map<String, Object?>),
      );
    } catch (_) {
      // A copy from an older card format is no copy.
      return null;
    }
  }

  @override
  bool get isAuthenticated => _client.auth.currentUser != null;

  /// Asks a card operation. A refusal, a failed call and an answer that is
  /// no answer all become a [TasteCardGatewayException] of [operation], with
  /// the server's error code when it gave one.
  Future<T> _ask<T>(
    TasteCardGatewayOperation operation,
    Future<T> Function() ask,
  ) async {
    try {
      return await ask();
    } on wire.ApiFailure catch (error) {
      throw TasteCardGatewayException(
        operation,
        code: error.code,
        retryAt: error.retryAt,
      );
    } catch (error) {
      throw TasteCardGatewayException(operation, cause: error);
    }
  }

  /// Keeps the card as it was read, for the next time it is opened.
  TasteCardResult _keep(String resultId, wire.TasteCard card) {
    unawaited(
      saved?.write(_savedName(resultId), card.toJson(), keepNewest: _cardsKept),
    );
    return TasteCardWire.result(card);
  }

  @override
  Future<TasteCardCreateOutcome> create(CreateTasteCardResultRequest request) =>
      _ask(
        TasteCardGatewayOperation.create,
        () async => TasteCardWire.outcome(
          await request.sendTo(
            _api,
            adVisit:
                request.anonymousSessionId != null &&
                    adVisit?.activeAt(DateTime.now()) == true
                ? adVisit
                : null,
          ),
        ),
      );

  @override
  Future<TasteCardResult> previewVisitorCard(
    TasteCardPendingConversion ticket,
  ) => _ask(
    TasteCardGatewayOperation.preview,
    () async => TasteCardWire.result(
      await _api.openVisitorTasteCard(
        resultId: ticket.resultId,
        anonymousSessionId: ticket.anonymousSessionId,
        conversionToken: ticket.conversionToken,
      ),
    ),
  );

  @override
  Future<void> recordHandoff(
    TasteCardPendingConversion ticket, {
    required String platform,
    required bool arrived,
    bool displayed = false,
  }) async {
    if (!AppConfig.countsUsage) return;
    await _api.recordCardHandoff(
      resultId: ticket.resultId,
      anonymousSessionId: ticket.anonymousSessionId,
      conversionToken: ticket.conversionToken,
      platform: platform,
      arrived: arrived,
      displayed: displayed ? true : null,
    );
  }

  @override
  Future<TasteCardResult> convert(
    AnonymousTasteCardConversionRequest request,
  ) => _ask(
    TasteCardGatewayOperation.convert,
    () async => TasteCardWire.result(
      await _api.convertTasteCard(
        anonymousSessionId: request.anonymousSessionId,
        resultId: request.resultId,
        conversionToken: request.conversionToken,
        idempotencyKey: request.idempotencyKey,
      ),
    ),
  );

  @override
  Future<TasteCardResult> fetchOwnedResult(String resultId) async {
    try {
      return await _ask(
        TasteCardGatewayOperation.detail,
        () async =>
            _keep(resultId, await _api.getTasteCard(resultId: resultId)),
      );
    } on TasteCardGatewayException catch (error) {
      if (error.code == wire.FailureCode.resultNotFound.wire) {
        unawaited(saved?.remove(_savedName(resultId)));
      }
      rethrow;
    }
  }

  @override
  Future<TasteCardAnswers> loadAnswers(String resultId) => _ask(
    TasteCardGatewayOperation.answers,
    () async => TasteCardWire.answers(
      await _api.getTasteCardAnswers(resultId: resultId),
    ),
  );

  @override
  Future<TasteCardNoteViewData?> previewNote(
    String resultId,
    Map<String, List<String>> answers,
  ) => _ask(TasteCardGatewayOperation.preview, () async {
    final preview = await _api.previewTasteCardNote(
      resultId: resultId,
      answers: TasteCardWire.answersSent(answers),
    );
    final note = preview.note;
    return note == null ? null : TasteCardWire.note(note);
  });

  @override
  Future<TasteCardResult> reviseAnswers(
    String resultId,
    Map<String, List<String>> answers,
  ) => _ask(
    TasteCardGatewayOperation.revise,
    // The copy the phone kept is of the card before it was written again.
    () async => _keep(
      resultId,
      await _api.reviseTasteCard(
        resultId: resultId,
        answers: TasteCardWire.answersSent(answers),
      ),
    ),
  );

  @override
  Future<void> deleteOwnedResult(String resultId) async {
    try {
      await _ask(
        TasteCardGatewayOperation.delete,
        () => _api.deleteTasteCard(resultId: resultId),
      );
    } on TasteCardGatewayException catch (error) {
      // The card is already gone: an earlier request deleted it and its
      // answer was lost, or the delete was sent twice. That is what was
      // asked for.
      if (error.code != wire.FailureCode.resultNotFound.wire) rethrow;
    }
    // Gone from the phone once the server has let it go: a delete that
    // failed leaves the copy, which still opens without a connection.
    unawaited(saved?.remove(_savedName(resultId)));
  }
}
