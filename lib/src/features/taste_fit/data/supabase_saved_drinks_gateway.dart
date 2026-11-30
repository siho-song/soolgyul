import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/signed_in.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../catalog/data/catalog_drink_row.dart';
import 'recent_fit_drinks.dart';
import 'saved_drinks_gateway.dart';
import 'taste_fit_verdict.dart';

class SupabaseSavedDrinksGateway
    implements SavedDrinksGateway, RecentFitDrinks {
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
  Future<List<CatalogDrink>> recentFitDrinks({int limit = 10}) async {
    final rows =
        await askAsSignedIn<dynamic>(
              _client,
              (_) => _client.rpc(
                'soolgyul_my_recent_fit_drinks',
                params: {'p_limit': limit},
              ),
            )
            as List<dynamic>;
    return [
      for (final row in rows)
        if (row is Map)
          ?catalogDrinkFromRow(_client, Map<String, dynamic>.from(row)),
    ];
  }

  @override
  Future<void> noteFitView(String drinkId) async {
    _userId;
    await _client.rpc(
      'soolgyul_note_my_fit_view',
      params: {'p_alcohol_item_id': drinkId},
    );
  }

  @override
  Future<void> clearRecentFitDrinks() async {
    _userId;
    await _client.rpc('soolgyul_clear_my_recent_fit_drinks');
  }
}
