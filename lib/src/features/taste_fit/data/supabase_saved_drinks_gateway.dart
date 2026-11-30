import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/signed_in.dart';
import '../../catalog/data/catalog_drink_row.dart';
import 'fit_judgments.dart';
import 'saved_drinks_gateway.dart';
import 'taste_fit_verdict.dart';

class SupabaseSavedDrinksGateway implements SavedDrinksGateway, FitJudgments {
  const SupabaseSavedDrinksGateway(this._client);
  final SupabaseClient _client;
  static const pageSize = 30;

  String get _userId => signedInUserId(_client);

  @override
  Future<SavedDrinksPage> fetch({int offset = 0}) async {
    // Catalog tables are not client-readable, so the owner RPC joins each
    // saved bottle with what a search row carries.
    final response =
        await askAsSignedIn<dynamic>(
              _client,
              (_) => _client.rpc(
                'soolgyul_my_saved_drinks',
                params: {'p_offset': offset, 'p_limit': pageSize},
              ),
            )
            as Map<String, dynamic>;
    return SavedDrinksPage(
      total: response['total'] as int,
      drinks: [
        for (final row in response['drinks'] as List)
          if (row is Map)
            ?catalogDrinkFromRow(_client, Map<String, dynamic>.from(row)),
      ],
    );
  }

  @override
  Future<bool> isSaved(String drinkId) async {
    final rows = await askAsSignedIn(
      _client,
      (userId) => _client
          .from('user_saved_drinks')
          .select('alcohol_item_id')
          .eq('user_id', userId)
          .eq('alcohol_item_id', drinkId)
          .limit(1),
    );
    return rows.isNotEmpty;
  }

  @override
  Future<void> save(String drinkId, {TasteFitBadge? badge}) async {
    _userId;
    await _client.rpc(
      'soolgyul_save_my_drink',
      params: {'p_alcohol_item_id': drinkId, 'p_fit_badge': badge?.wire},
    );
  }

  @override
  Future<void> unsave(String drinkId) async {
    _userId;
    await _client.rpc(
      'soolgyul_unsave_my_drink',
      params: {'p_alcohol_item_id': drinkId},
    );
  }

  @override
  Future<FitJudgmentsPage> judgments({
    FitJudgmentSource? source,
    int offset = 0,
    int limit = 20,
  }) async {
    final response =
        await askAsSignedIn<dynamic>(
              _client,
              (_) => _client.rpc(
                'soolgyul_my_fit_judgments',
                params: {
                  'p_source': source?.wire,
                  'p_offset': offset,
                  'p_limit': limit,
                },
              ),
            )
            as Map<String, dynamic>;
    return FitJudgmentsPage(
      total: response['total'] as int,
      judgments: [
        for (final row in response['judgments'] as List)
          if (row is Map) ?_judgmentFrom(Map<String, dynamic>.from(row)),
      ],
    );
  }

  /// A judgment of a known source, with the drinks the app can show.
  FitJudgment? _judgmentFrom(Map<String, dynamic> row) {
    final source = FitJudgmentSource.fromWire(row['source']);
    final judgedAt = DateTime.tryParse('${row['judged_at']}');
    if (source == null || judgedAt == null) return null;
    final drinks = [
      for (final drink in (row['drinks'] as List?) ?? const <Object>[])
        if (drink is Map)
          ?catalogDrinkFromRow(_client, Map<String, dynamic>.from(drink)),
    ];
    if (drinks.isEmpty) return null;
    return FitJudgment(
      id: row['id'] as String,
      source: source,
      judgedAt: judgedAt.toLocal(),
      drinks: drinks,
    );
  }

  @override
  Future<String?> keepJudgment(
    FitJudgmentSource source,
    List<String> drinkIds, {
    String? judgmentId,
  }) async {
    _userId;
    return await _client.rpc(
          'soolgyul_keep_my_fit_judgment',
          params: {
            'p_source': source.wire,
            'p_drink_ids': drinkIds,
            'p_judgment_id': judgmentId,
          },
        )
        as String?;
  }

  @override
  Future<void> deleteJudgments(List<String> judgmentIds) async {
    _userId;
    await _client.rpc(
      'soolgyul_delete_my_fit_judgments',
      params: {'p_judgment_ids': judgmentIds},
    );
  }

  @override
  Future<void> clearJudgments() async {
    _userId;
    await _client.rpc('soolgyul_clear_my_fit_judgments');
  }
}
