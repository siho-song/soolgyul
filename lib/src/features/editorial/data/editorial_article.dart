/// A post as readers see it: photos swiped through in order, the first one
/// being the cover, and a plain text with line breaks.
class EditorialArticle {
  const EditorialArticle({
    required this.id,
    required this.body,
    required this.publishedAt,
    required this.mediaAssets,
    required this.interestKeys,
    this.instagramUrl,
  });

  final String id;
  final String body;
  final DateTime publishedAt;

  /// Photos in gallery order.
  final List<EditorialMediaAsset> mediaAssets;

  /// The same post on Instagram; the post page offers it when set.
  final String? instagramUrl;

  /// The 주종 the post is about, by key. Empty means the post is not about a
  /// particular kind and suits every reader.
  final List<String> interestKeys;

  /// The first photo, which the feed shows for the post.
  EditorialMediaAsset? get coverMedia =>
      mediaAssets.isEmpty ? null : mediaAssets.first;

  List<EditorialMediaAsset> get gallery => mediaAssets;

  bool hasInterest(String key) => interestKeys.contains(key);
}

/// One photo of a post: at an address, or a picture shipped inside the app.
class EditorialMediaAsset {
  const EditorialMediaAsset({
    required this.id,
    this.publicUrl,
    this.assetPath,
    this.sortOrder = 0,
    this.storageBucket = '',
    this.storageObjectPath = '',
  });

  final String id;

  /// The photo's address; null for a picture shipped inside the app.
  final String? publicUrl;

  /// The picture inside the app the photo is; null for one at an address.
  final String? assetPath;

  /// Its place among the post's photos, as the administrator web orders
  /// them; a reader's posts come in order already.
  final int sortOrder;

  /// Where the administrator web keeps the file; a reader's posts carry
  /// neither.
  final String storageBucket;
  final String storageObjectPath;

  bool get isBundledAsset => assetPath != null;
}
