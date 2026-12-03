import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/recording/presentation/widgets/drink_result_photo.dart';

/// The boxes painted inside [area] with a fill, a shadow or an outline,
/// leaving out the frames behind bottle photos and the lines between parts.
/// A part that lies on the page's paper has none.
List<BoxDecoration> paintedBoxes(WidgetTester tester, Finder area) {
  Set<Widget> inside(Type type) => tester
      .widgetList(
        find.descendant(
          of: find.descendant(of: area, matching: find.byType(type)),
          matching: find.byType(Container),
        ),
      )
      .toSet();
  final kept = <Widget>{...inside(DrinkResultPhoto), ...inside(Divider)};
  return <BoxDecoration>[
    for (final box in tester.widgetList<Container>(
      find.descendant(of: area, matching: find.byType(Container)),
    ))
      if (!kept.contains(box))
        if (box.decoration case final BoxDecoration decoration
            when _paints(decoration))
          decoration,
  ];
}

bool _paints(BoxDecoration decoration) =>
    (decoration.color?.a ?? 0) > 0 ||
    (decoration.boxShadow?.isNotEmpty ?? false) ||
    decoration.border != null;
