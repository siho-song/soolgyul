import 'dart:async';

import '../../../core/contract/api.g.dart';
import '../../../core/saved_views.dart';
import '../../records/data/record_price.dart';
import '../../taste_card/data/taste_card_snapshot_view_data.dart'
    show TasteCardTagKind;
import 'preference_history_content.dart';

/// The 취향 tab's records through the contract's getMyDrinkHistory, and
/// the newest record's date through getMyRecordSummary.
class ContractPreferenceHistoryGateway
    implements PreferenceHistoryGateway, KeepsHistory {
  const ContractPreferenceHistoryGateway(this._api, {this.saved});
  final SoolgyulApi _api;

  /// Where the last answers are kept for the next launch; `null` keeps none.
  final SavedViews? saved;
  static const _latestName = 'latest';

  /// A year of months stays on the phone.
  static const _monthsKept = 12;

  static String _monthName(DateTime month) =>
      'history-${month.year}-${month.month.toString().padLeft(2, '0')}';

  @override
  Future<List<HistoryRecord>?> keptMonth(DateTime month) async {
    final copy = await saved?.read(_monthName(month));
    if (copy is! List) return null;
    try {
      return <HistoryRecord>[
        for (final entry in copy)
          _record(DrinkHistoryEntry.fromJson(entry! as Map<String, Object?>)),
      ];
    } on Object {
      // A copy kept in another shape is read again from the server.
      return null;
    }
  }

  @override
  Future<DateTime?> keptLatest() async {
    final copy = await saved?.read(_latestName);
    return copy is Map && copy['at'] is String
        ? DateTime.parse(copy['at'] as String).toLocal()
        : null;
  }

  @override
  Future<List<HistoryRecord>> loadMonth(DateTime month) async {
    final entries = await _api.getMyDrinkHistory(
      from: DateTime(month.year, month.month),
      to: DateTime(month.year, month.month + 1),
    );
    unawaited(
      saved?.write(_monthName(month), <Object?>[
        for (final entry in entries) entry.toJson(),
      ], keepNewest: _monthsKept),
    );
    return entries.map(_record).toList();
  }

  @override
  Future<List<HistoryRecord>> loadAll() async {
    final entries = await _api.getMyDrinkHistory();
    return entries.reversed.map(_record).toList();
  }

  @override
  Future<DateTime?> latestRecordedAt() async {
    final at = (await _api.getMyRecordSummary()).latestRecordedAt;
    unawaited(
      saved?.write(_latestName, <String, Object?>{
        'at': at?.toUtc().toIso8601String(),
      }),
    );
    return at?.toLocal();
  }

  HistoryRecord _record(DrinkHistoryEntry entry) => HistoryRecord(
    resultId: entry.cardId,
    title: entry.name,
    categoryKey: entry.categoryKey,
    categoryLabel: entry.categoryLabel,
    recordedAt: entry.recordedAt.toLocal(),
    tags: <HistoryTag>[
      for (final tag in entry.tags)
        HistoryTag(tag.label, TasteCardTagKind.values.byName(tag.kind.wire)),
    ],
    summary: entry.oneLine,
    note: entry.memo,
    price: entry.priceWon == null && entry.purchasePlace == null
        ? null
        : RecordPrice(amount: entry.priceWon, place: entry.purchasePlace),
    imageUrl: _api.url(entry.photoUrl),
  );
}
