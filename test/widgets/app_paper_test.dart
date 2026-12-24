import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/design/app_tokens.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/label_reading_screen.dart';
import 'package:soolgyul/src/widgets/app_paper.dart';
import 'package:soolgyul/src/widgets/app_screen.dart';
import 'package:soolgyul/src/widgets/app_top_bar.dart';

// Every page lies on the same smooth cream: the shared screen lays it, and a
// page's own scaffold and its header let it show.

void main() {
  testWidgets('the shared screen lays the paper under a scaffold and a '
      'header that let it show', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AppScreen(
          appBar: AppTopBar.back(onPressed: () {}, title: '제목'),
          child: const Text('내용'),
        ),
      ),
    );
    final paper = find.byType(AppPaper);
    expect(paper, findsOneWidget);
    expect(tester.getSize(paper), tester.getSize(find.byType(MaterialApp)));

    expect(
      tester
          .widget<ColoredBox>(
            find.descendant(of: paper, matching: find.byType(ColoredBox)).first,
          )
          .color,
      AppColors.surfaceCanvas,
    );

    final scaffold = tester.widget<Scaffold>(
      find.descendant(of: paper, matching: find.byType(Scaffold)),
    );
    expect(scaffold.backgroundColor, Colors.transparent);
    // The header paints no colour over the paper.
    final header = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(AppTopBar),
            matching: find.byType(Container),
          )
          .first,
    );
    expect((header.decoration! as BoxDecoration).color, isNull);
    expect(header.color, isNull);
  });

  testWidgets('a page outside the shared screen lies on the same paper', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: LabelReadingScreen(shots: const [], read: 1, onBack: () {}),
      ),
    );
    final paper = find.byType(AppPaper);
    expect(paper, findsOneWidget);
    expect(
      tester
          .widget<Scaffold>(
            find.descendant(of: paper, matching: find.byType(Scaffold)),
          )
          .backgroundColor,
      Colors.transparent,
    );
  });

  test('the scaffold of a page takes the same colour', () {
    expect(AppTheme.light.scaffoldBackgroundColor, AppColors.surfaceCanvas);
  });
}
