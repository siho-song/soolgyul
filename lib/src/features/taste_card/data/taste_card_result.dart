import 'package:flutter/foundation.dart';

import 'taste_card_snapshot_view_data.dart';

enum TasteCardOwnership { anonymous, saved }

enum TasteCardRetryError { catalogUnavailable, engineTemporarilyUnavailable }

@immutable
class TasteCardPendingConversion {
  const TasteCardPendingConversion({
    required this.anonymousSessionId,
    required this.resultId,
    required this.snapshotRef,
    required this.conversionToken,
  });

  final String anonymousSessionId;
  final String resultId;
  final String snapshotRef;
  final String conversionToken;
}

@immutable
class TasteCardResult {
  const TasteCardResult({
    required this.resultId,
    required this.snapshotRef,
    required this.ownership,
    required this.viewData,
    this.recordId,
    this.catalogItemId,
    this.pendingConversion,
    this.wire,
  });

  final String resultId;

  /// The server's answer the card was read from, as JSON: a web visitor's
  /// browser keeps it to show the card again after the page loads anew.
  /// `null` on a card made here and not read.
  final Object? wire;

  /// The drink record behind the card.
  final String? recordId;

  /// The catalog item the record is of, whose kind decides what its
  /// questions ask.
  final String? catalogItemId;
  final String snapshotRef;
  final TasteCardOwnership ownership;
  final TasteCardSnapshotViewData viewData;
  final TasteCardPendingConversion? pendingConversion;

  bool get isSaved => ownership == TasteCardOwnership.saved;
}

sealed class TasteCardCreateOutcome {
  const TasteCardCreateOutcome();
}

@immutable
final class TasteCardFinalOutcome extends TasteCardCreateOutcome {
  const TasteCardFinalOutcome(this.result);

  final TasteCardResult result;
}

@immutable
final class TasteCardRetryableOutcome extends TasteCardCreateOutcome {
  const TasteCardRetryableOutcome({
    required this.idempotencyKey,
    required this.attemptRef,
    required this.error,
    required this.retryAfter,
  });

  final String idempotencyKey;
  final String attemptRef;
  final TasteCardRetryError error;
  final Duration? retryAfter;
}
