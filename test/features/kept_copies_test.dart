import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:soolgyul/src/features/editorial/data/contract_editorial_article_gateway.dart';
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/core/contract/supabase_api_call.dart';
import 'package:soolgyul/src/features/preferences/data/contract_preference_history_gateway.dart';
import 'package:soolgyul/src/features/records/data/record_price.dart';
import 'package:soolgyul/src/features/profile/data/contract_profile_preferences_gateway.dart';
import 'package:soolgyul/src/features/profile/data/account_completion_draft.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_supabase.dart';
import '../support/memory_saved_views.dart';

// Each gateway keeps the server's answer on the phone as it loads it, and
// gives the same thing back from the phone without asking the server.

const _historyRows = <Object?>[
  <String, Object?>{
    'card_id': 'card-1',
    'recorded_at': '2026-10-01T03:00:00Z',
    'drink_id': 'item-1',
    'name': '발베니 더블우드 12년',
    'category_key': 'whisky',
    'category_label': '위스키',
    'photo_url':
        '/storage/v1/object/public/alcohol-product-images/whisky/item-1.webp',
    'memo': '부드러웠어요',
    'price_won': 52000,
    'purchase_place': '와인샵',
    'companion_place': '친구와 집에서',
    'pairing': null,
    'rating': 4.5,
  },
];
const _postRows = <Object?>[
  <String, Object?>{
    'id': '72000000-0000-4000-8000-000000000001',
    'body': '산미는 이런 느낌이에요',
    'instagram_url': null,
    'published_at': '2026-08-18T00:00:00Z',
    'photos': <Object?>[],
    'interest_keys': <Object?>['wine'],
  },
];

void main() {
  late SupabaseClient client;
  late SoolgyulApi api;
  late MemorySavedViews phone;
  late int serverCalls;

  setUp(() async {
    serverCalls = 0;
    phone = MemorySavedViews(account: 'user-1');
    client = fakeSupabaseClient((request) async {
      serverCalls += 1;
      final path = request.url.path;
      final Object body = switch (path) {
        _ when path.endsWith('/soolgyul_get_my_drink_history') => _historyRows,
        _ when path.endsWith('/soolgyul_get_my_record_summary') =>
          <String, Object?>{
            'card_count': 1,
            'latest_recorded_at': '2026-10-01T03:00:00Z',
          },
        _ when path.endsWith('/soolgyul_get_published_posts') => _postRows,
        _ when path.endsWith('/soolgyul_get_my_profile_preferences') =>
          <String, Object?>{
            'display_name': '민지',
            'interest_group_keys': <String>['wine', 'sake'],
            'gender': 'female',
          },
        _ when path.endsWith('/soolgyul_update_my_display_name') =>
          <String, Object?>{
            'display_name': (jsonDecode(request.body) as Map)['p_display_name'],
          },
        _ when path.endsWith('/soolgyul_replace_my_drink_interests') =>
          <String, Object?>{
            'interest_group_keys':
                (jsonDecode(request.body) as Map)['p_interest_group_keys'],
          },
        _ => <Object?>[],
      };
      return http.Response(
        jsonEncode(body),
        200,
        request: request,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    await signInFake(client);
    api = SoolgyulApi(
      supabaseApiCall(client),
      server: Uri.parse('https://example.supabase.co'),
    );
  });
  tearDown(() => client.dispose());

  /// Lets the unawaited write behind a load finish.
  Future<void> written() => Future<void>.delayed(Duration.zero);

  test(
    'a month of records and the newest date come back from the phone',
    () async {
      final month = DateTime(2026, 10);
      final gateway = ContractPreferenceHistoryGateway(api, saved: phone);
      expect(await gateway.keptMonth(month), isNull);
      expect(await gateway.keptLatest(), isNull);

      final loaded = await gateway.loadMonth(month);
      final latest = await gateway.latestRecordedAt();
      await written();
      final asked = serverCalls;
      final again = ContractPreferenceHistoryGateway(api, saved: phone);
      final kept = await again.keptMonth(month);

      expect(serverCalls, asked);
      expect(kept?.single.resultId, loaded.single.resultId);
      expect(kept?.single.title, '발베니 더블우드 12년');
      expect(kept?.single.imageUrl, loaded.single.imageUrl);
      expect(kept?.single.note, '부드러웠어요');
      // What the member wrote of the drinking.
      expect(
        kept?.single.price,
        const RecordPrice(amount: 52000, place: '와인샵'),
      );
      expect(kept?.single.companionPlace, '친구와 집에서');
      expect(kept?.single.pairing, isNull);
      expect(kept?.single.rating, 4.5);
      expect(await again.keptLatest(), latest);
      expect(await again.keptMonth(DateTime(2026, 9)), isNull);
    },
  );

  test('the posts come back from the phone', () async {
    final loaded = await ContractEditorialArticleGateway(
      api,
      saved: phone,
    ).fetchPublishedArticles();
    await written();
    final asked = serverCalls;
    final kept = await ContractEditorialArticleGateway(
      api,
      saved: phone,
    ).kept();

    expect(serverCalls, asked);
    expect(kept?.single.id, loaded.single.id);
    expect(kept?.single.body, '산미는 이런 느낌이에요');
    expect(kept?.single.interestKeys, <String>['wine']);
  });

  test('the profile comes back from the phone', () async {
    ContractProfilePreferencesGateway gateway() =>
        ContractProfilePreferencesGateway(api, saved: phone);
    expect(await gateway().kept(), isNull);

    await gateway().fetchProfilePreferences();
    await written();
    final asked = serverCalls;
    final kept = await gateway().kept();

    expect(serverCalls, asked);
    expect(kept?.displayName, '민지');
    expect(kept?.interests, <DrinkType>{DrinkType.wine, DrinkType.sake});
  });

  test('a saved nickname and 관심 주종 replace the phone\'s copy', () async {
    final gateway = ContractProfilePreferencesGateway(api, saved: phone);
    // Without a copy kept there is nothing to bring up to date.
    await gateway.updateDisplayName('새이름');
    expect(await gateway.kept(), isNull);

    await gateway.fetchProfilePreferences();
    await written();
    await gateway.updateDisplayName('새이름');
    await gateway.replaceDrinkInterests(<DrinkType>{
      DrinkType.whisky,
      DrinkType.sake,
    });
    final kept = await gateway.kept();
    expect(kept?.displayName, '새이름');
    expect(kept?.interests, <DrinkType>{DrinkType.whisky, DrinkType.sake});
    expect(kept?.gender, ProfileGender.female);
  });

  test('another account on the same phone gets none of it', () async {
    final month = DateTime(2026, 10);
    final gateway = ContractPreferenceHistoryGateway(api, saved: phone);
    await gateway.loadMonth(month);
    await gateway.latestRecordedAt();
    await written();
    expect(await gateway.keptLatest(), isNotNull);

    phone.account = 'user-2';
    final other = ContractPreferenceHistoryGateway(api, saved: phone);
    expect(await other.keptMonth(month), isNull);
    expect(await other.keptLatest(), isNull);
  });
}
