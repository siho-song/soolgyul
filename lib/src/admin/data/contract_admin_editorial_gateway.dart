import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/contract/api.g.dart';
import '../../core/errors/error_report.dart';
import '../../features/editorial/data/editorial_article.dart';
import '../admin_editorial_models.dart';
import 'admin_editorial_gateway.dart';

/// Sends a photo's bytes, typed [mediaType], to an upload address the server
/// handed out.
typedef PutPhoto =
    Future<void> Function(Uri url, List<int> bytes, String mediaType);

/// [PutPhoto] over HTTP: one PUT of the bytes, as a signed upload takes them.
PutPhoto httpPutPhoto(http.Client client, String apiKey) =>
    (url, bytes, mediaType) async {
      final response = await client.put(
        url,
        headers: <String, String>{
          'apikey': apiKey,
          'content-type': mediaType,
          'x-upsert': 'false',
        },
        body: bytes,
      );
      if (response.statusCode >= 300) {
        throw http.ClientException(
          'photo upload answered ${response.statusCode}',
          url,
        );
      }
    };

/// The administrator web's server calls through the contract's admin
/// operations; signing in and out goes through Supabase Auth.
class ContractAdminEditorialGateway implements AdminEditorialGateway {
  ContractAdminEditorialGateway(this._auth, this._api, this._putPhoto);

  /// Administrator accounts are Supabase email accounts the dashboard
  /// creates as `<login id>@admin.soolgyul.com`; the screen asks for the id.
  static const loginDomain = 'admin.soolgyul.com';

  static String loginEmail(String loginId) =>
      '${loginId.trim().toLowerCase()}@$loginDomain';

  final GoTrueClient _auth;
  final SoolgyulApi _api;
  final PutPhoto _putPhoto;

  @override
  AdminAuthSession? get currentSession =>
      _sessionFromUser(_auth.currentSession?.user);

  @override
  Stream<AdminAuthSession?> get sessionChanges => _auth.onAuthStateChange
      .map((state) => _sessionFromUser(state.session?.user))
      .distinct((left, right) => left?.userId == right?.userId);

  @override
  Future<void> signIn({
    required String loginId,
    required String password,
  }) async {
    try {
      await _auth.signInWithPassword(
        email: loginEmail(loginId),
        password: password,
      );
    } on AuthException catch (error, stack) {
      // A wrong id or password is an answer, not a fault. Other 400s (a
      // locked or unconfirmed account) fall through to a plain failure.
      if (error.code == AdminEditorialException.invalidCredentials) {
        throw const AdminEditorialException(
          AdminEditorialOperation.signIn,
          AdminEditorialException.invalidCredentials,
        );
      }
      _fail(AdminEditorialOperation.signIn, error, stack);
    } catch (error, stack) {
      _fail(AdminEditorialOperation.signIn, error, stack);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } catch (error, stack) {
      _fail(AdminEditorialOperation.signOut, error, stack);
    }
  }

  @override
  Future<AdminEditorialBootstrap?> loadBootstrap() async {
    if (currentSession == null) return null;
    final AdminRole? role;
    try {
      role = await _api.getMyAdminRole();
    } catch (error, stack) {
      _fail(AdminEditorialOperation.load, error, stack);
    }
    if (role == null) return null;
    return AdminEditorialBootstrap(role: role, articles: await fetchArticles());
  }

  @override
  Future<List<AdminEditorialArticle>> fetchArticles() => _run(
    AdminEditorialOperation.load,
    () async => List<AdminEditorialArticle>.unmodifiable(
      (await _api.listAdminArticles()).map(_article),
    ),
  );

  @override
  Future<String> saveArticle(AdminArticleDraft draft) => _run(
    AdminEditorialOperation.save,
    () => _api.saveAdminArticle(
      articleId: draft.id,
      articleBody: draft.body,
      articleStatus: draft.status,
      interestKeys: draft.interestKeys.toList(),
      instagramLink: draft.instagramUrl,
    ),
  );

  @override
  Future<void> changeStatus(String articleId, AdminArticleStatus status) =>
      _run(
        status == AdminArticleStatus.published
            ? AdminEditorialOperation.publish
            : AdminEditorialOperation.withdraw,
        () => _api.changeAdminArticleStatus(
          articleId: articleId,
          nextStatus: status,
        ),
      );

  @override
  Future<void> deleteDraft(String articleId) => _run(
    AdminEditorialOperation.delete,
    () => _api.deleteAdminArticleDraft(articleId: articleId),
  );

  /// The server hands out where the bytes go; once they are there, the
  /// photo is added to the post by the key it gave.
  @override
  Future<void> uploadMedia(AdminMediaUpload upload) =>
      _run(AdminEditorialOperation.upload, () async {
        final target = await _api.startAdminPhotoUpload(
          articleId: upload.articleId,
          format: _photoFormat(upload.mediaType),
        );
        try {
          await _putPhoto(
            Uri.parse(_api.url(target.uploadUrl)!),
            upload.bytes,
            upload.mediaType,
          );
          await _api.addAdminArticlePhoto(
            articleId: upload.articleId,
            uploadKey: target.uploadKey,
          );
        } catch (_) {
          // A file that arrived but was never added would stay unused.
          await _api
              .discardAdminPhotoUpload(uploadKey: target.uploadKey)
              .then<void>((_) {}, onError: (Object _) {});
          rethrow;
        }
      });

  @override
  Future<void> deleteMedia(EditorialMediaAsset media) => _run(
    AdminEditorialOperation.deleteMedia,
    () => _api.deleteAdminArticlePhoto(photoId: media.id),
  );

  @override
  Future<void> reorderMedia(String articleId, List<String> mediaIds) => _run(
    AdminEditorialOperation.reorderMedia,
    () => _api.reorderAdminArticlePhotos(
      articleId: articleId,
      photoIds: mediaIds,
    ),
  );

  @override
  Future<void> describeMedia(String articleId, Map<String, String?> altTexts) =>
      _run(
        AdminEditorialOperation.describeMedia,
        () => _api.describeAdminArticlePhotos(
          articleId: articleId,
          altTexts: altTexts,
        ),
      );

  @override
  Future<List<AdminSitePost>> fetchSitePosts() =>
      _run(AdminEditorialOperation.load, _api.listAdminSitePosts);

  @override
  Future<String> saveSitePost(AdminSitePostDraft draft) => _run(
    AdminEditorialOperation.save,
    () => _api.saveAdminSitePost(
      id: draft.id,
      kind: draft.kind,
      title: draft.title,
      body: draft.body,
      sortOrder: draft.sortOrder,
      status: draft.status,
    ),
  );

  @override
  Future<void> deleteSitePost(String id) => _run(
    AdminEditorialOperation.delete,
    () => _api.deleteAdminSitePost(id: id),
  );

  @override
  Future<List<AdminSupportInquiry>> fetchSupportInquiries() =>
      _run(AdminEditorialOperation.load, _api.listAdminSupportInquiries);

  @override
  Future<void> setSupportInquiryAnswered(String id, {required bool answered}) =>
      _run(
        AdminEditorialOperation.save,
        () => _api.setAdminSupportInquiryAnswered(
          inquiryId: id,
          answered: answered,
        ),
      );

  @override
  Future<List<String>> inquiryPhotoUrls(String inquiryId) => _run(
    AdminEditorialOperation.load,
    () async => <String>[
      for (final url in (await _api.getAdminInquiryPhotos(
        inquiryId: inquiryId,
      )).urls)
        _api.url(url)!,
    ],
  );

  @override
  Future<AdminInsights> loadInsights({required int? days}) => _run(
    AdminEditorialOperation.load,
    () => _api.getAdminInsights(days: days),
  );

  @override
  Future<AdminInsightSection> loadGaInsights({required int? days}) => _run(
    AdminEditorialOperation.load,
    () => _api.getAdminGaInsights(days: days),
  );

  @override
  Future<AdminMarketingPushOverview> loadMarketingPushOverview() =>
      _run(AdminEditorialOperation.load, _api.getAdminMarketingPushOverview);

  @override
  Future<AdminMarketingPushResult> sendMarketingPush({
    required String id,
    required String title,
    required String body,
  }) async {
    try {
      return await _api.sendAdminMarketingPush(
        id: id,
        title: title,
        body: body,
      );
    } catch (error, stack) {
      final refusal = switch (error) {
        ApiFailure(code: 'marketing_push_night_hours') =>
          AdminMarketingPushRefusal.nightHours,
        ApiFailure(code: 'marketing_push_already_sent') =>
          AdminMarketingPushRefusal.alreadySent,
        _ => null,
      };
      if (refusal == null) reportError(error, stack, where: 'admin:push');
      Error.throwWithStackTrace(AdminMarketingPushException(refusal), stack);
    }
  }

  /// Runs one server call; a failure is reported and becomes the console's
  /// own failure for [operation], with the cause's stack.
  static Future<T> _run<T>(
    AdminEditorialOperation operation,
    Future<T> Function() call,
  ) async {
    try {
      return await call();
    } catch (error, stack) {
      _fail(operation, error, stack);
    }
  }

  static Never _fail(
    AdminEditorialOperation operation,
    Object error,
    StackTrace stack,
  ) {
    reportError(error, stack, where: 'admin:${operation.name}');
    Error.throwWithStackTrace(AdminEditorialException(operation), stack);
  }

  static AdminPhotoFormat _photoFormat(String mediaType) => switch (mediaType) {
    'image/jpeg' => AdminPhotoFormat.jpeg,
    'image/png' => AdminPhotoFormat.png,
    'image/webp' => AdminPhotoFormat.webp,
    _ => throw ArgumentError.value(mediaType, 'mediaType'),
  };

  AdminEditorialArticle _article(AdminArticle article) => AdminEditorialArticle(
    id: article.id,
    body: article.body,
    instagramUrl: article.instagramUrl,
    status: article.status,
    publishedAt: article.publishedAt,
    updatedAt: article.updatedAt,
    mediaAssets: List<EditorialMediaAsset>.unmodifiable(<EditorialMediaAsset>[
      for (final (order, photo) in article.photos.indexed) _media(photo, order),
    ]),
    interestKeys: Set<String>.unmodifiable(article.interestKeys),
  );

  /// The app's post-photo value, which the screens shared with the member
  /// app draw: a URL from the server, or a photo shipped with the app.
  EditorialMediaAsset _media(AdminArticlePhoto photo, int order) {
    final appAsset = photo.appAsset;
    return EditorialMediaAsset(
      id: photo.id,
      assetPath: appAsset,
      sortOrder: order,
      publicUrl: _api.url(photo.url),
      altText: photo.altText,
    );
  }

  AdminAuthSession? _sessionFromUser(User? user) {
    if (user == null) return null;
    return AdminAuthSession(userId: user.id, email: user.email);
  }
}
