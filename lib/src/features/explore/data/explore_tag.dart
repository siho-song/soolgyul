import '../../../core/catalog/drink_type.dart';
import '../../editorial/data/editorial_article.dart';

/// A filter chip on the explore feed: one 주종. No tag chosen (전체) shows
/// every post; a post names its own as hashtags.
typedef ExploreTag = DrinkType;

extension ExploreTagText on DrinkType {
  String get hashtag => '#$label';

  bool matches(EditorialArticle article) => article.hasInterest(key);
}
