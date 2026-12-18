import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:soolgyul/src/admin/admin_editorial_models.dart';
import 'package:soolgyul/src/admin/data/admin_editorial_gateway.dart';
import 'package:soolgyul/src/admin/data/contract_admin_editorial_gateway.dart';
import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/core/contract/supabase_api_call.dart';
import 'package:soolgyul/src/core/errors/error_report.dart';
import 'package:soolgyul/src/features/editorial/data/editorial_article.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/fake_supabase.dart';

const _article = 'd0000000-0000-4000-8000-000000000001';
const _photo = 'e0000000-0000-4000-8000-000000000001';

// The administrator web reaches the server only through the contract's
// admin operations; it reads no table and names no bucket.
void main() {
  late List<String> reported;
  setUp(() {
    reported = <String>[];
    addTearDown(
      captureErrorReports((error, stack, where) => reported.add(where)),
    );
  });

  group('sign-in', () {
    Future<Object?> signInAnswered(String errorCode) async {
      final client = SupabaseClient(
        'https://example.supabase.co',
        'test-key',
        httpClient: MockClient(
          (request) async => _json(<String, dynamic>{
            'error_code': errorCode,
            'msg': 'no',
          }, 400),
        ),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(client.dispose);
      final gateway = ContractAdminEditorialGateway(
        client.auth,
        _api(client),
        (url, bytes, type) async {},
      );
      try {
        await gateway.signIn(loginId: 'editor', password: 'wrong');
      } catch (error) {
        return error;
      }
      return null;
    }

    test('a wrong id or password is named, not reported', () async {
      final error = await signInAnswered('invalid_credentials');
      expect(
        (error! as AdminEditorialException).message,
        AdminEditorialException.invalidCredentials,
      );
      expect(reported, isEmpty);
    });

    test('another 400 is a plain failure and is reported', () async {
      final error = await signInAnswered('email_not_confirmed');
      expect((error! as AdminEditorialException).message, isNull);
      expect(reported, <String>['admin:signIn']);
    });
  });

  group('signed in', () {
    late List<http.Request> requests;
    late Map<String, Object?> Function(http.Request request) answer;
    late List<(Uri, List<int>, String)> puts;
    late SupabaseClient client;
    late ContractAdminEditorialGateway gateway;
    Object? putFailure;

    setUp(() async {
      requests = <http.Request>[];
      puts = <(Uri, List<int>, String)>[];
      putFailure = null;
      answer = (request) => <String, Object?>{};
      client = fakeSupabaseClient((request) async {
        requests.add(request);
        final body = answer(request);
        return body.containsKey('error_code')
            ? _json(body, 409, request)
            : _json(body['answer'], 200, request);
      });
      await signInFake(client);
      gateway = ContractAdminEditorialGateway(client.auth, _api(client), (
        url,
        bytes,
        type,
      ) async {
        if (putFailure case final failure?) throw failure;
        puts.add((url, bytes, type));
      });
    });
    tearDown(() => client.dispose());

    Object? sent(http.Request request) => jsonDecode(request.body);

    test('a role and the posts make the console, with photo URLs whole', () async {
      answer = (request) => <String, Object?>{
        'answer': request.url.path.endsWith('soolgyul_admin_get_my_role')
            ? 'editor'
            : <Object?>[
                <String, Object?>{
                  'id': _article,
                  'body': '첫 줄\n둘째 줄',
                  'instagram_url': null,
                  'status': 'draft',
                  'published_at': null,
                  'updated_at': '2026-11-30T10:00:00+00:00',
                  'photos': <Object?>[
                    <String, Object?>{
                      'id': _photo,
                      'url':
                          '/storage/v1/object/public/soolgyul-editorial/a/b.jpg',
                      'app_asset': null,
                      'alt_text': '잔 모양 세 가지',
                    },
                    <String, Object?>{
                      'id': 'e0000000-0000-4000-8000-000000000002',
                      'url': null,
                      'app_asset': 'assets/editorial/cover.jpg',
                    },
                  ],
                  'interest_keys': <Object?>['wine'],
                },
              ],
      };
      final bootstrap = await gateway.loadBootstrap();
      expect(bootstrap!.role, AdminRole.editor);
      final article = bootstrap.articles.single;
      expect(article.label, '첫 줄');
      expect(article.interestKeys, <String>{'wine'});
      expect(
        article.coverMedia!.publicUrl,
        'https://example.supabase.co/storage/v1/object/public/soolgyul-editorial/a/b.jpg',
      );
      expect(article.coverMedia!.altText, '잔 모양 세 가지');
      final shipped = article.gallery.last;
      expect(shipped.altText, isNull);
      expect(shipped.isBundledAsset, isTrue);
      expect(shipped.assetPath, 'assets/editorial/cover.jpg');
      expect(shipped.sortOrder, 1);
      expect(requests.map((request) => request.url.path), <String>[
        '/rest/v1/rpc/soolgyul_admin_get_my_role',
        '/rest/v1/rpc/soolgyul_admin_list_editorial_articles',
      ]);
    });

    test('an account without a role gets no console', () async {
      answer = (request) => <String, Object?>{'answer': null};
      expect(await gateway.loadBootstrap(), isNull);
      expect(requests, hasLength(1));
    });

    test(
      'a photo goes where the server says, then is added by its key',
      () async {
        answer = (request) => <String, Object?>{
          'answer': request.url.path.endsWith('admin-article-photos')
              ? <String, Object?>{
                  'upload_url':
                      '/storage/v1/object/upload/sign/x/y.jpg?token=t',
                  'upload_key': '$_article/y.jpg',
                }
              : <String, Object?>{
                  'id': _photo,
                  'url': '/storage/v1/object/public/x/y.jpg',
                  'app_asset': null,
                },
        };
        await gateway.uploadMedia(
          const AdminMediaUpload(
            articleId: _article,
            fileName: 'one.jpg',
            mediaType: 'image/jpeg',
            bytes: <int>[1, 2],
          ),
        );
        expect(requests.map((request) => request.url.path), <String>[
          '/functions/v1/admin-article-photos',
          '/rest/v1/rpc/soolgyul_admin_add_editorial_photo',
        ]);
        expect(sent(requests.first), <String, Object?>{
          'article_id': _article,
          'format': 'jpeg',
        });
        expect(
          puts.single.$1.toString(),
          'https://example.supabase.co/storage/v1/object/upload/sign/x/y.jpg?token=t',
        );
        expect(puts.single.$2, <int>[1, 2]);
        expect(puts.single.$3, 'image/jpeg');
        expect(sent(requests.last), <String, Object?>{
          'p_article_id': _article,
          'p_upload_key': '$_article/y.jpg',
        });
      },
    );

    test('a photo whose bytes did not arrive is not added', () async {
      answer = (request) => <String, Object?>{
        'answer': <String, Object?>{
          'upload_url': '/storage/v1/object/upload/sign/x/y.jpg?token=t',
          'upload_key': '$_article/y.jpg',
        },
      };
      putFailure = StateError('storage refused the photo');
      await expectLater(
        gateway.uploadMedia(
          const AdminMediaUpload(
            articleId: _article,
            fileName: 'one.png',
            mediaType: 'image/png',
            bytes: <int>[1],
          ),
        ),
        throwsA(isA<AdminEditorialException>()),
      );
      // The key handed out is discarded, so no file is left unused.
      expect(requests, hasLength(2));
      expect(requests.last.method, 'DELETE');
      expect(
        requests.last.url.path,
        '/functions/v1/admin-article-photos/upload',
      );
      expect(requests.last.url.queryParameters, <String, String>{
        'upload_key': '$_article/y.jpg',
      });
      expect(reported, <String>['admin:upload']);
    });

    test('a photo that arrived but was not added is discarded', () async {
      answer = (request) => request.url.path.endsWith('add_editorial_photo')
          ? <String, Object?>{'error_code': 'article_not_editable'}
          : <String, Object?>{
              'answer': <String, Object?>{
                'upload_url': '/storage/v1/object/upload/sign/x/y.jpg?token=t',
                'upload_key': '$_article/y.jpg',
              },
            };
      await expectLater(
        gateway.uploadMedia(
          const AdminMediaUpload(
            articleId: _article,
            fileName: 'one.jpg',
            mediaType: 'image/jpeg',
            bytes: <int>[1],
          ),
        ),
        throwsA(isA<AdminEditorialException>()),
      );
      expect(puts, hasLength(1));
      expect(requests.map((request) => request.url.path), <String>[
        '/functions/v1/admin-article-photos',
        '/rest/v1/rpc/soolgyul_admin_add_editorial_photo',
        '/functions/v1/admin-article-photos/upload',
      ]);
    });

    test('photo descriptions go to the post in one call', () async {
      await gateway.describeMedia(_article, <String, String?>{
        _photo: '잔 모양 세 가지',
        'e0000000-0000-4000-8000-000000000002': null,
      });
      expect(
        requests.single.url.path,
        '/rest/v1/rpc/soolgyul_admin_describe_editorial_photos',
      );
      expect(sent(requests.single), <String, Object?>{
        'p_article_id': _article,
        'p_alt_texts': <String, Object?>{
          _photo: '잔 모양 세 가지',
          'e0000000-0000-4000-8000-000000000002': null,
        },
      });
    });

    test('a refused description is a describe failure', () async {
      answer = (request) => <String, Object?>{
        'error_code': 'x',
        'message': 'article_not_editable',
      };
      await expectLater(
        gateway.describeMedia(_article, <String, String?>{_photo: '설명'}),
        throwsA(
          isA<AdminEditorialException>().having(
            (error) => error.operation,
            'operation',
            AdminEditorialOperation.describeMedia,
          ),
        ),
      );
      expect(reported, <String>['admin:describeMedia']);
    });

    test('a photo is deleted by its id alone', () async {
      await gateway.deleteMedia(
        const EditorialMediaAsset(id: _photo, sortOrder: 0),
      );
      final request = requests.single;
      expect(request.method, 'DELETE');
      expect(request.url.path, '/functions/v1/admin-article-photos');
      expect(request.url.queryParameters, <String, String>{'photo_id': _photo});
    });

    test('an inquiry\'s photo links come whole from its id', () async {
      answer = (request) => <String, Object?>{
        'answer': <String, Object?>{
          'urls': <Object?>['/storage/v1/object/sign/p/a.jpg?token=t'],
        },
      };
      expect(await gateway.inquiryPhotoUrls('inquiry-1'), <String>[
        'https://example.supabase.co/storage/v1/object/sign/p/a.jpg?token=t',
      ]);
      expect(sent(requests.single), <String, Object?>{
        'inquiry_id': 'inquiry-1',
      });
    });

    test('the data asks for its period, all time as null', () async {
      answer = (request) => <String, Object?>{
        'answer': <String, Object?>{
          'days': null,
          'generated_at': '2026-12-18T00:30:00Z',
          'sections': <Object?>[
            <String, Object?>{
              'key': 'overview',
              'title': '한눈에',
              'note': null,
              'tables': <Object?>[
                <String, Object?>{
                  'key': 'totals',
                  'title': '고른 기간의 숫자',
                  'note': null,
                  'columns': <Object?>['수'],
                  'rows': <Object?>[
                    <String, Object?>{
                      'label': '새 회원',
                      'cells': <Object?>[
                        <String, Object?>{'value': 3, 'of': null},
                      ],
                    },
                  ],
                },
              ],
            },
          ],
        },
      };
      final insights = await gateway.loadInsights(days: null);
      expect(requests.single.url.path, '/rest/v1/rpc/soolgyul_admin_insights');
      expect(sent(requests.single), <String, Object?>{'p_days': null});
      expect(insights.sections.single.tables.single.rows.single.label, '새 회원');
    });

    test('the GA screen asks the function for the same period', () async {
      answer = (request) => <String, Object?>{
        'answer': <String, Object?>{
          'key': 'ga',
          'title': 'GA 기준',
          'note': null,
          'tables': <Object?>[],
        },
      };
      final ga = await gateway.loadGaInsights(days: 7);
      expect(requests.single.url.path, '/functions/v1/admin-ga-insights');
      expect(sent(requests.single), <String, Object?>{'days': 7});
      expect(ga.title, 'GA 기준');
    });

    test('a refused post save is reported as the console\'s failure', () async {
      answer = (request) => <String, Object?>{'error_code': 'x'};
      await expectLater(
        gateway.deleteSitePost('post-1'),
        throwsA(isA<AdminEditorialException>()),
      );
      expect(reported, <String>['admin:delete']);
    });

    test('a night-time send is named and not reported', () async {
      answer = (request) => <String, Object?>{
        'error_code': 'marketing_push_night_hours',
      };
      final error = await gateway
          .sendMarketingPush(id: 'push-1', title: 't', body: 'b')
          .then<Object?>((_) => null, onError: (Object error) => error);
      expect(
        (error! as AdminMarketingPushException).refusal,
        AdminMarketingPushRefusal.nightHours,
      );
      expect(reported, isEmpty);
    });
  });
}

SoolgyulApi _api(SupabaseClient client) => SoolgyulApi(
  supabaseApiCall(client),
  server: Uri.parse('https://example.supabase.co'),
);

http.Response _json(Object? body, int status, [http.Request? request]) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: <String, String>{'content-type': 'application/json'},
      request: request,
    );
