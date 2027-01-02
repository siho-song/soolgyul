import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/widgets/app_knob_gauge.dart';

void main() {
  Future<void> pump(
    WidgetTester tester, {
    int? level,
    ValueChanged<int?>? onChoose,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: AppKnobGauge(
          id: 'body',
          label: '바디',
          level: level,
          ends: const ('라이트', '풀바디'),
          wordAt: (level) => '$level단',
          onChoose: onChoose,
        ),
      ),
    ),
  );
  String word(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const ValueKey('gauge-word:body'))).data!;

  testWidgets('it says the step chosen at its upper right, and nothing '
      'before one is', (tester) async {
    final chosen = <int?>[];
    await pump(tester, onChoose: chosen.add);
    expect(word(tester), isEmpty);
    expect(find.text('라이트'), findsOneWidget);
    expect(find.text('풀바디'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('gauge:body:4')));
    expect(chosen, [4]);

    await pump(tester, level: 4, onChoose: chosen.add);
    await tester.pumpAndSettle();
    expect(word(tester), '4단');
    await tester.tap(find.byKey(const ValueKey('gauge:body:4')));
    expect(chosen, [4, null]);
    expect(
      tester.getCenter(find.text('4단')).dy,
      closeTo(tester.getCenter(find.text('바디')).dy, 4),
    );
  });

  testWidgets('with nothing to call it is only read', (tester) async {
    await pump(tester, level: 2);
    expect(word(tester), '2단');
    expect(find.byKey(const ValueKey('gauge:body:4')), findsNothing);
    final slider = tester.widget<Semantics>(
      find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.slider == true,
      ),
    );
    expect(slider.properties.value, '2단');
    expect(slider.properties.onIncrease, isNull);
    expect(slider.properties.onDecrease, isNull);
  });
}
