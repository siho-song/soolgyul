import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens a saved card's ⋯ and chooses [label] (공개 범위, 수정 or 삭제).
Future<void> chooseCardAction(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(const ValueKey<String>('taste-card-more')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey<String>('choice-$label')));
  await tester.pumpAndSettle();
}
