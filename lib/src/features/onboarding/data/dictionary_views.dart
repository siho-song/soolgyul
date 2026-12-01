/// The dictionary's words for what is sensed (catalog/dictionary/senses.json),
/// read for the names of the aromas a reader may pick: a card names its
/// aromas by them, and their pictures are found by them.
library;

const _senseType = {
  'descriptor': 'aroma',
  'texture': 'texture',
  'finish_character': 'finish_character',
};

/// One word with its type, family and the word above it.
typedef _Row = ({
  Map<String, dynamic> word,
  String type,
  String? family,
  String? above,
});

final _rowsOf = Expando<List<_Row>>();

List<_Row> _rows(Map<String, dynamic> senses) =>
    _rowsOf[senses] ??= _walkSenses(senses);

List<_Row> _walkSenses(Map<String, dynamic> senses) {
  final out = <_Row>[];
  void walk(List words, String type, String? family, String? above) {
    for (final raw in words) {
      final word = Map<String, dynamic>.from(raw as Map);
      out.add((word: word, type: type, family: family, above: above));
      walk(word['words'] as List? ?? const [], type, family, word['key']);
    }
  }

  for (final raw in senses['families'] as List) {
    final family = raw as Map;
    walk(
      family['words'] as List,
      _senseType[family['of']]!,
      family['key'] as String,
      null,
    );
  }
  for (final entry in (senses['words_of_no_family'] as Map).entries) {
    walk(entry.value as List, entry.key as String, null, null);
  }
  return out;
}

Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};

/// The dictionary's word of every aroma a reader may pick, by key, in the
/// order they are offered.
Map<String, String> offeredAromaLabels(Map<String, dynamic> senses) {
  final offered =
      [
        for (final r in _rows(senses))
          if (r.word['choice'] != null && r.type == 'aroma') r,
      ]..sort(
        (a, b) => (_map(a.word['choice'])['order'] as int).compareTo(
          _map(b.word['choice'])['order'] as int,
        ),
      );
  return {
    for (final r in offered)
      if (((_map(r.word['choice'])['said_of'] ?? r.word['said_of'] ?? const [])
              as List)
          .contains('aroma'))
        r.word['key'] as String: r.word['ko'] as String,
  };
}
