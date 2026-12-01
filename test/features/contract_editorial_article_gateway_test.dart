import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/core/contract/supabase_api_call.dart';
import 'package:soolgyul/src/features/editorial/data/contract_editorial_article_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_supabase.dart';

// The explore tab's posts come from the contract's getPublishedPosts, newest
// first with each photo's address; the app reads no post table.
const _posts = <Object?>[
  <String, Object?>{
    'id': '72000000-0000-4000-8000-000000000002',
    'body': '요즘 내추럴 와인이 주목받는 이유',
    'instagram_url': null,
    'published_at': '2026-08-20T00:00:00Z',
    'photos': <Object?>[],
    'interest_keys': <Object?>[],
  },
  <String, Object?>{
    'id': '72000000-0000-4000-8000-000000000001',
    'body': '산미는 이런 느낌이에요\n\n레몬처럼 상큼했어요',
    'instagram_url': 'https://www.instagram.com/p/ABC123/',
    'published_at': '2026-08-18T00:00:00Z',
    'photos': <Object?>[
      <String, Object?>{
        'id': '73000000-0000-4000-8000-000000000001',
        'url': null,
        'asset_path': 'assets/images/login/login_hero.png',
      },
      <String, Object?>{
        'id': '73000000-0000-4000-8000-000000000002',
        'url':
            '/storage/v1/object/public/editorial-media/articles/acidity/glass.jpg',
        'asset_path': null,
        'alt_text': '튤립 잔에 담긴 와인',
      },
    ],
    'interest_keys': <Object?>['korean_traditional', 'wine'],
  },
];

void main() {
  late SupabaseClient client;
  late List<http.Request> requests;
  var failing = false;

  SoolgyulApi apiOf(SupabaseClient client) => SoolgyulApi(
    supabaseApiCall(client),
    server: Uri.parse('https://example.supabase.co'),
  );

  setUp(() {
    requests = [];
    failing = false;
    client = fakeSupabaseClient((request) async {
      requests.add(request);
      return http.Response(
        failing ? '{"message":"refused"}' : jsonEncode(_posts),
        failing ? 400 : 200,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    });
  });
  tearDown(() => client.dispose());

  test('published posts are read as the server orders them, with their '
      'photos and interests', () async {
    final articles = await ContractEditorialArticleGateway(
      apiOf(client),
    ).fetchPublishedArticles();

    expect(
      requests.single.url.path,
      '/rest/v1/rpc/soolgyul_get_published_posts',
    );
    expect(articles.map((a) => a.id), [
      '72000000-0000-4000-8000-000000000002',
      '72000000-0000-4000-8000-000000000001',
    ]);
    final article = articles.last;
    expect(article.body, '산미는 이런 느낌이에요\n\n레몬처럼 상큼했어요');
    expect(article.instagramUrl, 'https://www.instagram.com/p/ABC123/');
    expect(articles.first.instagramUrl, isNull);
    expect(article.publishedAt, DateTime.utc(2026, 8, 18));
    expect(article.interestKeys, ['korean_traditional', 'wine']);

    // The bundled photo first and so the cover, then the stored one at the
    // address the server gave, read against the server's.
    final cover = article.coverMedia!;
    expect(cover.isBundledAsset, isTrue);
    expect(cover.assetPath, 'assets/images/login/login_hero.png');
    expect(cover.publicUrl, isNull);
    final photo = article.mediaAssets.last;
    expect(
      photo.publicUrl,
      'https://example.supabase.co/storage/v1/object/public/editorial-media/articles/acidity/glass.jpg',
    );
    expect(photo.isBundledAsset, isFalse);
    expect(photo.altText, '튤립 잔에 담긴 와인');
    expect(cover.altText, isNull);
    expect(article.gallery.map((m) => m.id), [cover.id, photo.id]);
    expect(articles.first.mediaAssets, isEmpty);
    expect(articles.first.coverMedia, isNull);
    expect(articles.first.interestKeys, isEmpty);
  });

  test('screens that open one after another share one read', () async {
    final gateway = ContractEditorialArticleGateway(apiOf(client));

    // The explore tab and a post's related posts ask at the same moment.
    final both = await Future.wait(<Future<Object?>>[
      gateway.fetchPublishedArticles(),
      gateway.fetchPublishedArticles(),
    ]);
    await gateway.fetchPublishedArticles();

    expect(requests, hasLength(1));
    expect(both.first, same(both.last));
  });

  test("a reader's pull reads again, and the screens after it share that "
      'read', () async {
    final gateway = ContractEditorialArticleGateway(apiOf(client));

    await gateway.fetchPublishedArticles();
    await gateway.rereadPublishedArticles();
    await gateway.fetchPublishedArticles();

    expect(requests, hasLength(2));
  });

  test('whether a post is still published is a fresh read the other '
      'screens then share', () async {
    final gateway = ContractEditorialArticleGateway(apiOf(client));
    await gateway.fetchPublishedArticles();

    expect(
      await gateway.isPublished('72000000-0000-4000-8000-000000000001'),
      isTrue,
    );
    expect(
      await gateway.isPublished('72000000-0000-4000-8000-000000000009'),
      isFalse,
    );
    await gateway.fetchPublishedArticles();
    expect(requests, hasLength(3));
  });

  test('a failed read is not kept', () async {
    failing = true;
    final gateway = ContractEditorialArticleGateway(apiOf(client));

    await expectLater(gateway.fetchPublishedArticles(), throwsA(anything));
    failing = false;

    expect(await gateway.fetchPublishedArticles(), hasLength(2));
    expect(requests, hasLength(2));
  });
}
