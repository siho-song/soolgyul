import '../../../core/catalog/drink_type.dart';
import '../../editorial/data/editorial_article.dart';

/// A filter chip on the explore feed: one 주종. No tag chosen (전체) shows
/// every post; a post names its own as hashtags.
typedef ExploreTag = DrinkType;

extension ExploreTagText on DrinkType {
  String get hashtag => '#$label';

  /// A post that names no 주종 suits every reader: it shows under every
  /// chip, as the admin page tells the editor.
  bool matches(EditorialArticle article) =>
      article.interestKeys.isEmpty || article.hasInterest(key);
}

/// What a screen reader says for a post's cover: its first line, or for a
/// post of photos alone the day it was posted and its 주종, then the
/// editor's description of the cover photo when there is one.
String articleSpokenName(EditorialArticle article) {
  final name = _articleName(article);
  final description = article.coverMedia?.altText?.trim() ?? '';
  return description.isEmpty ? name : '$name. $description';
}

String _articleName(EditorialArticle article) {
  for (final line in article.body.split('\n')) {
    if (line.trim().isNotEmpty) return line.trim();
  }
  final kinds = <String>[
    for (final tag in ExploreTag.values)
      if (article.hasInterest(tag.key)) tag.label,
  ];
  final day = article.publishedAt.toLocal();
  return '${day.month}월 ${day.day}일에 올린 ${kinds.isEmpty ? '' : '${kinds.join(', ')} '}이야기';
}
