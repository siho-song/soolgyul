import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/widgets/word_wrapped_text.dart';

Widget _in(double width, String text, {int maxLines = 2}) => MaterialApp(
  home: Align(
    alignment: Alignment.topLeft,
    child: SizedBox(
      width: width,
      child: WordWrappedText(
        text,
        maxLines: maxLines,
        style: const TextStyle(fontSize: 10),
      ),
    ),
  ),
);

Text _shown(WidgetTester tester) => tester.widget<Text>(find.byType(Text));

void main() {
  testWidgets('a name that fits stays on one line', (tester) async {
    await tester.pumpWidget(_in(400, '샹베르탱 그랑 크뤼'));
    expect(_shown(tester).data, '샹베르탱 그랑 크뤼');
  });

  testWidgets('lines break between words, never inside one', (tester) async {
    // Ahem is one em wide per character: 10 px a character, 90 px a line.
    await tester.pumpWidget(_in(90, '샹베르탱 그랑 크뤼 도멘', maxLines: 3));
    expect(_shown(tester).data, '샹베르탱 그랑\n크뤼 도멘');
  });

  testWidgets('past the last line the rest is cut with an ellipsis', (
    tester,
  ) async {
    await tester.pumpWidget(_in(90, '샹베르탱 그랑 크뤼 도멘 뒤 클로 드 라 로슈'));
    final text = _shown(tester);
    expect(text.maxLines, 2);
    expect(text.overflow, TextOverflow.ellipsis);
    expect(text.data!.split('\n').length, 2);
    expect(text.data!.split('\n').first, '샹베르탱 그랑');
  });

  testWidgets('a screen reader reads the whole name once', (tester) async {
    await tester.pumpWidget(_in(90, '샹베르탱 그랑 크뤼 도멘'));
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics && widget.properties.label == '샹베르탱 그랑 크뤼 도멘',
      ),
      findsOneWidget,
    );
  });
}
