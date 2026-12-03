import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/core/sensory/sensory_gauges.dart';

import 'sensory_fixtures.dart';

// The questionnaire's gauge sheet (catalog/sensory/gauge-definitions.json)
// read the way the server reads it, so tests can build the gauges a kind
// is asked without a server. The app itself is served its gauges.

/// `catalog/sensory/gauge-definitions.json`: every kind's gauges, which of
/// them a style of the kind is shown, and the name the catalog gives each
/// gauge's axis. The server and the tools read the same file.
class SensoryGaugeDefinitions {
  SensoryGaugeDefinitions.fromJson(Map<String, dynamic> json) {
    if (json['version'] != 2) {
      throw const FormatException('Unsupported gauge definitions');
    }
    _axisOfCatalog = <String, String>{
      for (final raw in json['axes'] as List)
        _text(raw as Map, 'catalog'): _text(raw, 'axis'),
    };
    final kinds = <String, _GaugeKind>{
      for (final MapEntry(:key, :value) in (json['kinds'] as Map).entries)
        key as String: _GaugeKind.fromJson(value as Map),
    };
    final fallback = json['fallback'] as Map;
    final fallbackKind = kinds[fallback['kind']];
    if (fallbackKind == null) {
      throw const FormatException('Unknown fallback gauge kind');
    }
    final axes = (fallback['palate_axes'] as List).cast<String>();
    _kinds = kinds;
    _fallback = GaugeSet(
      palate: [
        for (final axis in axes)
          fallbackKind.palate
              .firstWhere((entry) => entry.gauge.axis == axis)
              .gauge,
      ],
      finish: fallbackKind.finish,
    );
  }

  late final Map<String, _GaugeKind> _kinds;
  late final GaugeSet _fallback;
  late final Map<String, String> _axisOfCatalog;

  /// The gauge axis a level of the catalog is drawn on: it calls 탄닌
  /// astringency and 탄산 carbonation. Null for a level no gauge draws.
  String? axisOfCatalogLevel(String level) => _axisOfCatalog[level];

  /// The gauges of a drink of [categoryKey] and [styleKey]. A style-bound
  /// gauge (타닌, 탄산감, 증류식 소주의 눈금) is shown only to its styles. A
  /// category without gauges of its own, or none, is asked the fallback set.
  GaugeSet forDrink(String? categoryKey, String? styleKey) {
    final kind = _kinds[categoryKey];
    if (kind == null) return _fallback;
    return GaugeSet(
      palate: [
        for (final entry in kind.palate)
          if (entry.shownTo(styleKey)) entry.gauge,
      ],
      finish: kind.finish,
    );
  }

  /// A bottle's [levels], 1 to 5 by the catalog's name for each, on the
  /// gauges a drink of [categoryKey] and [styleKey] is asked, in the sheet's
  /// order. A gauge the bottle has no level for is left out, and so is a
  /// level on an axis the drink is not asked (a white wine's 탄닌).
  List<({SensoryGauge gauge, int level})> rowsFor(
    String? categoryKey,
    String? styleKey,
    Map<String, int> levels,
  ) {
    final levelOf = <String, int>{
      for (final MapEntry(key: name, value: level) in levels.entries)
        ?axisOfCatalogLevel(name): level.clamp(1, 5),
    };
    final asked = forDrink(categoryKey, styleKey);
    return [
      for (final gauge in asked.palate.followedBy(asked.finish))
        if (levelOf[gauge.axis] case final level?) (gauge: gauge, level: level),
    ];
  }
}

class _GaugeKind {
  _GaugeKind.fromJson(Map json)
    : palate = [
        for (final raw in json['palate'] as List) _ShownGauge(raw as Map),
      ],
      finish = [
        for (final raw in json['finish'] as List) _readGauge(raw as Map),
      ];

  final List<_ShownGauge> palate;
  final List<SensoryGauge> finish;
}

/// A palate gauge and the styles it is shown to. Without a `show` rule it is
/// shown to every drink of its kind; `styles` names the only styles that see
/// it, `except_styles` the ones that do not (a distilled soju is asked as a
/// spirit, not on the gauges of a brewed drink).
class _ShownGauge {
  _ShownGauge(Map json)
    : gauge = _readGauge(json),
      _styles = _styleList(json, 'styles'),
      _exceptStyles = _styleList(json, 'except_styles'),
      _unknownStyle = switch (json['show']) {
        final Map show => show['unknown_style'] == true,
        _ => false,
      };

  final SensoryGauge gauge;
  final List<String>? _styles;
  final List<String>? _exceptStyles;
  final bool _unknownStyle;

  bool shownTo(String? styleKey) {
    final styles = _styles;
    if (styles != null) {
      return styleKey == null ? _unknownStyle : styles.contains(styleKey);
    }
    return !(_exceptStyles?.contains(styleKey) ?? false);
  }
}

List<String>? _styleList(Map json, String field) {
  final show = json['show'];
  final styles = show is Map ? show[field] : null;
  return styles is List ? styles.cast<String>() : null;
}

SensoryGauge _readGauge(Map json) => SensoryGauge(
  axis: _text(json, 'axis'),
  label: _text(json, 'label_ko'),
  ends: switch (json['ends_ko']) {
    [final String low, final String high] => (low, high),
    null => null,
    _ => throw FormatException('Invalid gauge ends: ${json['axis']}'),
  },
  levels: [
    for (final raw in json['levels'] as List)
      GaugeLevel(
        term: _text(raw as Map, 'term'),
        hint: raw['hint'] == null ? null : _text(raw, 'hint'),
      ),
  ],
);

String _text(Map row, String field) {
  final value = row[field];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('Missing gauge $field');
  }
  return value;
}

/// The gauges the server gives a drink of [category] and [style] whose
/// bottle has [levels], by the catalog's name of each: those its kind is
/// asked, in the sheet's order and words.
List<TasteFitGauge> fitGauges(
  String? category,
  String? style,
  Map<String, int> levels,
) => <TasteFitGauge>[
  for (final (:gauge, :level) in SensoryGaugeDefinitions.fromJson(
    readJsonAsset('catalog/sensory/gauge-definitions.json'),
  ).rowsFor(category, style, levels))
    TasteFitGauge(
      axis: gauge.axis,
      label: gauge.label,
      level: level,
      ends: switch (gauge.ends) {
        (final low, final high) => <String>[low, high],
        null => null,
      },
    ),
];
