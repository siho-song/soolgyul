import 'dart:async';

import '../../../core/contract/api.g.dart';
import '../../../core/kept_first.dart';
import '../../../core/saved_views.dart';
import 'editorial_article.dart';
import 'editorial_article_gateway.dart';

/// The explore tab's posts through the contract's getPublishedPosts, which
/// answers them newest first with each photo's address.
class ContractEditorialArticleGateway
    implements
        EditorialArticleGateway,
        RereadsPublishedArticles,
        ChecksPublishedArticle,
        KeepsLast<List<EditorialArticle>> {
  ContractEditorialArticleGateway(this._api, {this.saved});

  final SoolgyulApi _api;

  /// Where the last list of posts is kept for the next launch; `null` keeps
  /// none.
  final SavedViews? saved;
  static const _savedName = 'posts';

  @override
  Future<List<EditorialArticle>?> kept() async {
    final copy = await saved?.read(_savedName);
    if (copy is! List) return null;
    try {
      return _articles(<PublishedPost>[
        for (final post in copy)
          PublishedPost.fromJson(Map<String, Object?>.from(post! as Map)),
      ]);
    } on Object {
      // A copy kept in another shape is read again from the server.
      return null;
    }
  }

  /// The published list is the same for every reader and changes only when
  /// an editor publishes. One read serves every screen that asks within
  /// this window: the explore tab and a post's related posts.
  static const _publishedFreshFor = Duration(minutes: 10);
  Future<List<EditorialArticle>>? _published;
  DateTime _publishedReadAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  Future<List<EditorialArticle>> fetchPublishedArticles() {
    final kept = _published;
    if (kept != null &&
        DateTime.now().difference(_publishedReadAt) < _publishedFreshFor) {
      return kept;
    }
    return rereadPublishedArticles();
  }

  /// Asks the server whatever was read before; the screens that ask after
  /// it share this read.
  @override
  Future<List<EditorialArticle>> rereadPublishedArticles() {
    final read = _readPublishedArticles();
    _published = read;
    _publishedReadAt = DateTime.now();
    // A failed read is not kept; the next screen asks again.
    read.then<void>(
      (_) {},
      onError: (Object _) {
        if (identical(_published, read)) _published = null;
      },
    );
    return read;
  }

  /// Reads the published posts again, so a withdrawn post also leaves the
  /// list kept for the other screens.
  @override
  Future<bool> isPublished(String articleId) async {
    final articles = await rereadPublishedArticles();
    return articles.any((article) => article.id == articleId);
  }

  Future<List<EditorialArticle>> _readPublishedArticles() async {
    try {
      final posts = await _api.getPublishedPosts();
      unawaited(
        saved?.write(_savedName, <Object?>[
          for (final post in posts) post.toJson(),
        ]),
      );
      return _articles(posts);
    } catch (error) {
      throw EditorialArticleGatewayException(cause: error);
    }
  }

  List<EditorialArticle> _articles(List<PublishedPost> posts) =>
      List<EditorialArticle>.unmodifiable(<EditorialArticle>[
        for (final post in posts)
          EditorialArticle(
            id: post.id,
            body: post.body,
            instagramUrl: post.instagramUrl,
            publishedAt: post.publishedAt,
            mediaAssets:
                List<EditorialMediaAsset>.unmodifiable(<EditorialMediaAsset>[
                  for (final (index, photo) in post.photos.indexed)
                    EditorialMediaAsset(
                      id: photo.id,
                      publicUrl: _api.url(photo.url),
                      assetPath: photo.assetPath,
                      sortOrder: index,
                      altText: photo.altText,
                    ),
                ]),
            interestKeys: List<String>.unmodifiable(post.interestKeys),
          ),
      ]);
}
