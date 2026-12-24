import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/features/home_tour/presentation/widgets/home_tour.dart';
import 'package:soolgyul/src/widgets/app_term_tooltip.dart';

import '../support/app_test_harness.dart';

// The tour's steps on the first card, over a page with the card's two tabs.

const _word = ValueKey<String>('word');
const _reasons = ValueKey<String>('reasons');
const _note = ValueKey<String>('note');

class _CardPage extends StatefulWidget {
  const _CardPage();

  @override
  State<_CardPage> createState() => _CardPageState();
}

class _CardPageState extends State<_CardPage> {
  bool _onNote = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final step = HomeTourScope.maybeOf(context)?.step;
    if (step != null) _onNote = step == HomeTourStep.note;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _onNote ? 1 : 0,
      children: <Widget>[
        ListView(
          children: <Widget>[
            const SizedBox(height: 420),
            TourSpot(
              step: HomeTourStep.card,
              child: Container(
                key: _reasons,
                height: 160,
                color: Colors.white,
                alignment: Alignment.center,
                child: Builder(
                  builder: (context) => TourSpot(
                    step: HomeTourStep.term,
                    onTap: () => unawaited(
                      showTermTooltip(context, title: '타닌', text: '떫은맛이에요'),
                    ),
                    child: const Text('타닌', key: _word),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 900),
          ],
        ),
        ListView(
          children: const <Widget>[
            SizedBox(height: 900),
            TourSpot(
              step: HomeTourStep.note,
              child: SizedBox(key: _note, height: 120, child: Text('총평')),
            ),
            SizedBox(height: 40),
          ],
        ),
      ],
    ),
  );
}

final _dim = find.byKey(const ValueKey<String>('home-tour-dim'));

const HomeTourCard _whole = (note: true, liked: true, burden: true, term: true);

Future<(HomeTour, List<String>)> _open(
  WidgetTester tester, {
  HomeTourCard card = _whole,
  HomeTourStep at = HomeTourStep.note,
}) async {
  useTestViewport(tester);
  final tour = HomeTour();
  addTearDown(tour.dispose);
  final asked = <String>[];
  await tester.pumpWidget(
    HomeTourScope(
      tour: tour,
      child: MaterialApp(
        theme: AppTheme.light,
        home: const _CardPage(),
        builder: (context, child) => Stack(
          children: <Widget>[
            child!,
            HomeTourLayer(
              tour: tour,
              onSpot: (step, _) => asked.add('spot ${step.name}'),
              onNext: () => asked.add('next'),
            ),
          ],
        ),
      ),
    ),
  );
  tour
    ..begin(card, nickname: '수연')
    ..goTo(at);
  await _look(tester);
  return (tour, asked);
}

Future<void> _look(WidgetTester tester) async {
  await tester.pumpAndSettle();
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  test('it is as long as the first card makes it', () {
    final tour = HomeTour();
    addTearDown(tour.dispose);
    int long({bool note = true, bool term = true}) {
      tour.begin((
        note: note,
        liked: false,
        burden: false,
        term: term,
      ), nickname: '');
      return tour.steps.length;
    }

    expect(long(), 7);
    expect(long(term: false), 6);
    expect(long(note: false), 6);
    expect(long(note: false, term: false), 5);
    expect(tour.sawNote, isFalse);

    // On from each to the next, and nowhere from the last.
    long();
    for (final step in HomeTourStep.values) {
      expect(tour.step, step);
      expect(tour.goOn(), step != HomeTourStep.term);
    }
    expect(tour.sawNote, isTrue);
    tour.end();
    expect(tour.sawNote, isTrue);
    tour.forget();
    expect(tour.sawNote, isFalse);
  });

  testWidgets('the note is brought up from down its page, over the bubble\'s '
      'words, and only its button goes on', (tester) async {
    final (_, asked) = await _open(tester);
    expect(find.text('5/7'), findsOneWidget);
    expect(find.text('알려 주신 맛을\n제가 노트로 정리해 뒀어요'), findsOneWidget);
    final note = tester.getRect(find.byKey(_note));
    expect(note.bottom, tester.getSize(find.byType(MaterialApp)).height);
    expect(
      tester.getRect(find.textContaining('제가 노트로')).bottom,
      lessThan(note.top),
    );
    await tester.tapAt(note.center);
    expect(asked, isEmpty);
    await tester.tap(find.text('다음'));
    expect(asked, <String>['next']);
  });

  testWidgets('the card asks for its word, whose balloon the next step opens '
      'and speaks of', (tester) async {
    final (tour, asked) = await _open(tester, at: HomeTourStep.card);
    expect(find.text('6/7'), findsOneWidget);
    expect(find.text('밑줄 친 단어를 눌러볼까요?'), findsOneWidget);
    expect(find.text('건너뛰기'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.byKey(_word)));
    expect(asked, <String>['spot card']);
    expect(find.byType(TermTooltipLayer), findsNothing);

    tour.goOn();
    await _look(tester);
    expect(find.byType(TermTooltipLayer), findsOneWidget);
    expect(find.text('7/7'), findsOneWidget);
    final words = tester.getRect(find.textContaining('제가 정리해뒀어요'));
    expect(words.overlaps(tester.getRect(find.text('떫은맛이에요'))), isFalse);
    expect(words.overlaps(tester.getRect(find.byKey(_word))), isFalse);
    expect(find.textContaining('수연님 용어 사전에'), findsOneWidget);
    await tester.tap(find.text('알겠어요'));
    expect(asked, <String>['spot card', 'next']);
  });

  for (final (card, title, body) in <(HomeTourCard, String, String)>[
    (
      (note: true, liked: true, burden: false, term: true),
      '좋게 느끼신 점을 풀어뒀어요',
      '밑줄 친 단어를 눌러볼까요?',
    ),
    (
      (note: true, liked: false, burden: true, term: false),
      '부담으로 느끼신 점을 풀어뒀어요',
      '다음 한 잔은 이 점을 피해서 찾아 드릴게요',
    ),
    (
      (note: true, liked: false, burden: false, term: false),
      '이 한 잔을 카드로 정리해뒀어요',
      '맛을 알려 주시면 이유까지 풀어 드릴게요',
    ),
  ]) {
    testWidgets('on the card: $title', (tester) async {
      final (tour, asked) = await _open(
        tester,
        card: card,
        at: HomeTourStep.card,
      );
      expect(find.text(title), findsOneWidget);
      expect(find.text(body), findsOneWidget);
      expect(find.text('6/${tour.steps.length}'), findsOneWidget);
      if (card.term) return;
      // With no word to touch it goes on by its button.
      await tester.tapAt(tester.getCenter(find.byKey(_reasons)));
      expect(asked, isEmpty);
      await tester.tap(find.text('다음'));
      expect(asked, <String>['next']);
    });
  }

  testWidgets('건너뛰기 ends it on the card', (tester) async {
    final (tour, _) = await _open(tester, at: HomeTourStep.card);
    await tester.tap(find.text('건너뛰기'));
    await _look(tester);
    expect(tour.step, isNull);
    expect(_dim, findsNothing);
  });
}
