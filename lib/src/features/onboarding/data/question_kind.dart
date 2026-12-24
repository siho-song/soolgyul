import '../../../core/sensory/gauge_step_words.dart';
import '../../catalog/data/catalog_drink.dart';

/// The 주종 and the kind of the drink the questions are about, by the
/// catalog's keys (`wine`, `red_wine`): what the questions call it, and
/// whose words its gauges speak in.
class QuestionKind {
  const QuestionKind({this.category, this.style});

  /// The kind of [drink]: its own keys, or those its 주종 stands for on a
  /// drink that came without them.
  factory QuestionKind.of(CatalogDrink drink) {
    final (category, style) = switch (drink.category) {
      DrinkCategory.redWine => ('wine', 'red_wine'),
      DrinkCategory.whiteWine => ('wine', 'white_wine'),
      DrinkCategory.sparklingWine => ('wine', 'sparkling_wine'),
      DrinkCategory.whisky => ('whisky', null),
      DrinkCategory.sake => ('sake', null),
      DrinkCategory.koreanTraditional => ('korean_traditional', null),
      DrinkCategory.other || DrinkCategory.unknown => (null, null),
    };
    return QuestionKind(
      category: drink.categoryKey ?? category,
      style: drink.styleKey ?? style,
    );
  }

  final String? category;
  final String? style;

  static const _soju = 'distilled_soju';

  /// What the drink is called: 위스키, 레드 와인, 사케.
  String get name => switch ((category, style)) {
    ('wine', 'red_wine') => '레드 와인',
    ('wine', 'white_wine') => '화이트 와인',
    ('wine', 'sparkling_wine') => '스파클링 와인',
    ('wine', 'rose_wine') => '로제 와인',
    ('wine', 'orange_wine') => '오렌지 와인',
    ('wine', _) => '와인',
    ('whisky', _) => '위스키',
    ('sake', _) => '사케',
    ('korean_traditional', _soju) => '소주',
    ('korean_traditional', _) => '전통주',
    _ => '이런 술',
  };

  /// A drink of no known 주종 is asked a wine's gauges.
  GaugeWordKind get words => switch ((category, style)) {
    ('whisky', _) => GaugeWordKind.whisky,
    ('sake', _) => GaugeWordKind.sake,
    ('korean_traditional', _soju) => GaugeWordKind.soju,
    ('korean_traditional', _) => GaugeWordKind.traditional,
    _ => GaugeWordKind.wine,
  };
}
