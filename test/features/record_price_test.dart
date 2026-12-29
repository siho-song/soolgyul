import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/errors/error_report.dart';
import 'package:soolgyul/src/core/kept_draft.dart';
import 'package:soolgyul/src/core/sensory/revisit_intent.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/design/app_tokens.dart';
import 'package:soolgyul/src/features/preferences/data/preference_history_content.dart';
import 'package:soolgyul/src/features/preferences/presentation/history/preference_history_daily_records.dart';
import 'package:soolgyul/src/features/records/data/record_price.dart';
import 'package:soolgyul/src/features/records/data/tasting_note_gateway.dart';
import 'package:soolgyul/src/features/records/presentation/widgets/record_memo_editor.dart';
import 'package:soolgyul/src/features/records/presentation/widgets/record_price_editor.dart';
import 'package:soolgyul/src/features/records/presentation/widgets/tasting_note_editor.dart';
import 'package:soolgyul/src/features/taste_card/presentation/taste_card_screen.dart';
import 'package:soolgyul/src/features/taste_card/presentation/widgets/taste_card_header_actions.dart';
import 'package:soolgyul/src/features/taste_card/presentation/widgets/taste_card_note_opener.dart';
import 'package:soolgyul/src/widgets/app_text_field.dart';

import 'package:soolgyul/src/features/onboarding/presentation/widgets/sensory_inputs.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_answers_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_note_view_data.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_result.dart';
import 'package:soolgyul/src/features/taste_card/presentation/widgets/taste_card_answers_editor.dart';

import '../support/memory_saved_views.dart';
import '../support/sensory_fixtures.dart';
import '../support/taste_card_envelopes.dart';
import 'package:soolgyul/src/widgets/app_icon.dart';
import '../support/app_icon_finder.dart';
import '../support/tasting_notes.dart';

// The 테이스팅 노트 is read until the header's 수정 turns it into one form,
// which the header's 완료 keeps at once; and the price as lists show it.

/// A record's tasting note, whose 총평 is 진한 시라 unless [stored] says
/// otherwise.
class _Notes extends FakeTastingNotes {
  _Notes([Map<String, Object?>? stored]) : super({'memo': '진한 시라', ...?stored});
  set fail(bool value) => fails = value;

  /// What reading the note fails with; null reads it.
  Object? loadFailure;

  /// Holds each save until it completes.
  Completer<void>? held;

  @override
  Future<TastingNote> load(String recordId) async {
    if (loadFailure case final failure?) throw failure;
    return super.load(recordId);
  }

  @override
  Future<TastingNote> save(String recordId, TastingNotePatch patch) async {
    await held?.future;
    return super.save(recordId, patch);
  }
}

class _Answers implements TasteCardAnswersGateway {
  _Answers({this.revisit, this.stored = gaugeNoteAnswers});

  final Map<String, List<String>> stored;

  /// The stored answer to 재음용 의사, in place of the fixture's.
  final String? revisit;
  int revisions = 0;

  /// What reading the answers fails with; null reads them.
  Object? loadFailure;

  /// Holds the read until it completes.
  Completer<void>? held;

  @override
  Future<TasteCardAnswers> loadAnswers(String resultId) async {
    await held?.future;
    if (loadFailure case final failure?) throw failure;
    return _stored();
  }

  TasteCardAnswers _stored() => TasteCardAnswers(
    revisable: true,
    answers: {
      ...stored,
      if (revisit case final revisit?) 'sensory_revisit': [revisit],
    },
  );

  @override
  Future<TasteCardResult> reviseAnswers(
    String resultId,
    Map<String, List<String>> answers,
  ) async {
    revisions++;
    throw UnimplementedError();
  }

  /// The corrections the note was asked for, in order.
  final previews = <Map<String, List<String>>>[];

  @override
  Future<TasteCardNoteViewData?> previewNote(
    String resultId,
    Map<String, List<String>> answers,
  ) async {
    previews.add(answers);
    return null;
  }

  @override
  Future<TasteCardResult> fetchOwnedResult(String resultId) =>
      throw UnimplementedError();
}

TasteCardAnswersEditor _answersEditor(_Answers gateway) {
  return TasteCardAnswersEditor(
    resultId: 'result',
    gateway: gateway,
    loadQuestions: () async => questionnaireData('wine', 'red_wine'),
  );
}

/// Opens the form with the answers read, which takes real time.
Future<void> _editWithAnswers(
  WidgetTester tester,
  TasteCardNoteOpener opener,
) async {
  opener.open(TasteCardNoteSlot.edit);
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

const _filled = <String, Object?>{
  'pairing': '양갈비 스테이크',
  'companion_place': '친구와 집에서',
  'purchased_on': '2026-09-01',
};

const _priced = <String, Object?>{'price_won': 89000, 'purchase_place': '와인샵'};

Future<TasteCardNoteOpener> _open(
  WidgetTester tester, {
  required _Notes notes,
  bool header = false,
  bool justMade = false,
  bool openNote = true,
  TasteCardAnswersEditor? answers,
  double width = 402,
  List<String>? nose,
  String? revisit,
  KeptDraft? kept,
  String category = 'wine',
}) async {
  tester.view.physicalSize = Size(width, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final envelope = validEnvelope();
  (envelope['alcohol_identification']! as Map)['category'] = category;
  final note = viewOf(envelope)['note'] = gaugeNoteJson()
    ..['serving'] = <String, Object?>{
      'label': '음용 방식',
      'prompt': '마신 방식을 모두 골라 주세요',
      'options': <Object?>[
        <String, Object?>{'key': 'open_now', 'label': '바로 오픈'},
        <String, Object?>{
          'key': 'decanting',
          'label': '디캔터 사용(디캔팅)',
          'short': '디캔팅',
        },
      ],
    };
  // A record whose 재음용 의사 was skipped, written in [revisit].
  if (revisit != null) {
    note['revisit'] = revisit;
    ((note['words']! as Map)['revisit']! as Map)['revisit:unsure'] = revisit;
  }
  if (nose != null) {
    note['nose'] = <Object?>[
      <String, Object?>{
        'label': '마음에 들었어요',
        'marks': <Object?>[
          for (final name in nose)
            <String, Object?>{'label': name, 'felt': 'liked'},
        ],
      },
    ];
  }
  final entries = TastingNoteEditor(recordId: 'record', gateway: notes);
  final price = RecordPriceEditor(note: entries);
  final memoEditor = RecordMemoEditor(note: entries);
  final opener = TasteCardNoteOpener();
  addTearDown(entries.dispose);
  addTearDown(price.dispose);
  addTearDown(memoEditor.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        appBar: header
            ? AppBar(
                actions: <Widget>[
                  TasteCardHeaderActions(
                    onEdit: () => opener.open(TasteCardNoteSlot.edit),
                  ),
                ],
              )
            : null,
        body: TasteCardScreen(
          viewData: readCard(envelope).viewData,
          noteEntries: entries,
          recordPrice: price,
          recordMemo: memoEditor,
          noteOpener: opener,
          offerNoteForm: justMade,
          answers: answers,
          keptNote: kept,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (openNote) await _toTab(tester, 'note');
  return opener;
}

Future<void> _toTab(WidgetTester tester, String tab) async {
  await tester.tap(find.byKey(ValueKey<String>('taste-card-tab-$tab')));
  await tester.pumpAndSettle();
}

Future<void> _edit(WidgetTester tester, TasteCardNoteOpener opener) async {
  opener.open(TasteCardNoteSlot.edit);
  await tester.pumpAndSettle();
}

/// The bar of the two tabs.
final _tabBar = find
    .ancestor(
      of: find.byKey(const ValueKey('taste-card-tab-card')),
      matching: find.byType(Row),
    )
    .first;

Finder _box(String key) => find.descendant(
  of: find.byKey(ValueKey<String>('taste-card-note-$key')),
  matching: find.byType(EditableText),
);

bool _red(WidgetTester tester, String key) => tester
    .widget<AppTextField>(find.byKey(ValueKey<String>('taste-card-note-$key')))
    .hasError;

String _text(WidgetTester tester, String key) =>
    tester.widget<EditableText>(_box(key)).controller.text;

HistoryRecord _record(String id, {RecordPrice? price}) => HistoryRecord(
  resultId: id,
  title: '테스트 리슬링',
  categoryKey: 'wine',
  categoryLabel: '와인',
  recordedAt: DateTime(2026, 11, 8, 20, 10),
  price: price,
);

void main() {
  test('a price reads with thousands separators and the place', () {
    expect(formatWon(1), '1');
    expect(formatWon(38000), '38,000');
    expect(formatWon(10000000), '10,000,000');
    expect(
      const RecordPrice(amount: 38000, place: '와인샵').line,
      '구매 정보: 38,000원 · 와인샵',
    );
    expect(const RecordPrice(place: '와인샵').infoLine, '와인샵');
  });

  testWidgets('read, the note shows what is written as cells and offers '
      'nothing to change', (tester) async {
    await _open(tester, notes: _Notes({..._filled, ..._priced}));
    for (final text in [
      '2026.09.01',
      '친구와 집에서',
      '양갈비 스테이크',
      '89,000원',
      '와인샵',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.textContaining('진한 시라'), findsOneWidget);
    expect(find.byKey(const ValueKey('taste-card-note-form')), findsNothing);
    expect(find.text('다시 고르기'), findsNothing);
    expect(find.text('수정'), findsNothing);
    expect(find.text('+ 입력'), findsNothing);
    expect(find.byType(EditableText), findsNothing);
  });

  testWidgets('수정 opens the note in edit mode', (tester) async {
    final opener = await _open(tester, notes: _Notes(_filled), header: true);
    await tester.tap(find.byKey(const ValueKey('taste-card-tab-card')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('taste-card-edit')));
    await tester.pumpAndSettle();
    expect(opener.editing, isTrue);
    expect(find.byKey(const ValueKey('taste-card-note-form')), findsOneWidget);
  });

  testWidgets('while the note is written the tabs are closed and dimmed; '
      'they come back when it ends by 완료, by back or by 그만두기', (tester) async {
    final opener = await _open(tester, notes: _Notes(_filled));
    final cardTab = find.byKey(const ValueKey('taste-card-tab-card'));
    final form = find.byKey(const ValueKey('taste-card-note-form'));
    Color? tabColor(String label) => tester
        .widget<Text>(find.descendant(of: _tabBar, matching: find.text(label)))
        .style
        ?.color;
    final open = (card: tabColor('술결 카드'), note: tabColor('테이스팅 노트'));
    expect(open.card, isNot(open.note));

    Future<void> expectClosed() async {
      expect(opener.editing, isTrue);
      expect(tabColor('술결 카드'), AppColors.controlInactive);
      expect(tabColor('테이스팅 노트'), AppColors.controlInactive);
      await tester.tap(cardTab);
      await tester.pumpAndSettle();
      // Still the note's form: the card did not come up under it.
      expect(form, findsOneWidget);
      expect(_box('pairing').hitTestable(), findsOneWidget);
      expect(opener.editing, isTrue);
    }

    Future<void> expectOpen() async {
      expect(opener.editing, isFalse);
      expect(tabColor('술결 카드'), open.card);
      expect(tabColor('테이스팅 노트'), open.note);
      await _toTab(tester, 'card');
      expect(tabColor('술결 카드'), open.note);
      await _toTab(tester, 'note');
    }

    // Left by 완료 with nothing changed.
    await _edit(tester, opener);
    await expectClosed();
    expect(await opener.done(), isTrue);
    await tester.pumpAndSettle();
    await expectOpen();

    // Left by back with nothing changed.
    await _edit(tester, opener);
    await expectClosed();
    await opener.back();
    await tester.pumpAndSettle();
    await expectOpen();

    // Left by back over a change: the tabs stay closed while the question
    // is up and under 계속 수정, and come back with 그만두기.
    await _edit(tester, opener);
    await tester.enterText(_box('pairing'), '치즈');
    await tester.pump();
    unawaited(opener.back());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('taste-card-note-stay')));
    await tester.pumpAndSettle();
    await expectClosed();
    unawaited(opener.back());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('taste-card-note-leave')));
    await tester.pumpAndSettle();
    await expectOpen();
  });

  testWidgets('edit mode left by 완료 or back reads the note from its top', (
    tester,
  ) async {
    final opener = await _open(tester, notes: _Notes(_filled));
    // A phone's height, so the form runs past the screen.
    tester.view.physicalSize = const Size(402, 874);
    await tester.pumpAndSettle();
    final scroll = find.byKey(const ValueKey('taste-card-note-scroll'));
    ScrollPosition position() => tester
        .state<ScrollableState>(
          find.descendant(of: scroll, matching: find.byType(Scrollable)).first,
        )
        .position;

    Future<void> editDownThePage() async {
      await _edit(tester, opener);
      position().jumpTo(200);
      await tester.pumpAndSettle();
      expect(position().pixels, 200);
    }

    await editDownThePage();
    expect(await opener.done(), isTrue);
    await tester.pumpAndSettle();
    expect(position().pixels, 0);

    await editDownThePage();
    await opener.back();
    await tester.pumpAndSettle();
    expect(position().pixels, 0);
  });

  testWidgets('a card just made offers its form once, on the first visit '
      'to the note; 나중에 leaves it read', (tester) async {
    final opener = await _open(tester, notes: _Notes(), justMade: true);
    expect(find.text('테이스팅 노트를 채웠어요.'), findsOneWidget);
    // Only what the form asks for today: no 마신 날짜.
    expect(find.text('가격, 페어링 등 다른 정보들도 작성해 보세요.'), findsOneWidget);
    expect(find.textContaining('마신 날짜'), findsNothing);
    await tester.tap(find.text('나중에'));
    await tester.pumpAndSettle();
    expect(opener.editing, isFalse);
    expect(find.byKey(const ValueKey('taste-card-note-form')), findsNothing);
    await _toTab(tester, 'card');
    await _toTab(tester, 'note');
    expect(find.text('테이스팅 노트를 채웠어요.'), findsNothing);
  });

  testWidgets('작성하기 opens the note in edit mode', (tester) async {
    final opener = await _open(tester, notes: _Notes(), justMade: true);
    await tester.tap(find.text('작성하기'));
    await tester.pumpAndSettle();
    expect(opener.editing, isTrue);
    expect(find.byKey(const ValueKey('taste-card-note-form')), findsOneWidget);
  });

  testWidgets('a saved card opened again offers nothing', (tester) async {
    await _open(tester, notes: _Notes());
    expect(find.text('테이스팅 노트를 채웠어요.'), findsNothing);
  });

  testWidgets('back in edit mode, with changes, asks first: 계속 수정 '
      'stays, 그만두기 returns to the note read, the change dropped', (
    tester,
  ) async {
    final opener = await _open(tester, notes: _Notes(_filled));
    await _edit(tester, opener);
    await tester.enterText(_box('pairing'), '치즈');
    await tester.pump();
    PopScope<Object?> pop() =>
        tester.widget<PopScope<Object?>>(find.byType(PopScope<Object?>).last);
    expect(pop().canPop, isFalse);
    // The Android back, and the header's arrow, which goes the same way.
    pop().onPopInvokedWithResult?.call(false, null);
    await tester.pumpAndSettle();
    expect(find.text('수정을 그만둘까요?'), findsOneWidget);
    expect(find.text('수정 중인 내용은 저장되지 않고 사라져요.'), findsOneWidget);
    await tester.tap(find.text('계속 수정'));
    await tester.pumpAndSettle();
    expect(opener.editing, isTrue);
    expect(_text(tester, 'pairing'), '치즈');
    unawaited(opener.back());
    await tester.pumpAndSettle();
    await tester.tap(find.text('그만두기'));
    await tester.pumpAndSettle();
    expect(opener.editing, isFalse);
    // Still on the card, read, with the stored words.
    expect(find.byType(TasteCardScreen), findsOneWidget);
    expect(find.text('양갈비 스테이크'), findsOneWidget);
    expect(find.text('치즈'), findsNothing);
  });

  testWidgets('back in edit mode with nothing changed returns to the note '
      'read at once', (tester) async {
    final opener = await _open(tester, notes: _Notes(_filled));
    await _edit(tester, opener);
    tester
        .widget<PopScope<Object?>>(find.byType(PopScope<Object?>).last)
        .onPopInvokedWithResult
        ?.call(false, null);
    await tester.pumpAndSettle();
    expect(find.text('수정을 그만둘까요?'), findsNothing);
    expect(opener.editing, isFalse);
    expect(find.byKey(const ValueKey('taste-card-note-form')), findsNothing);
  });

  testWidgets('음용 방식 is chosen, not typed: it opens its options and shows '
      'what was chosen', (tester) async {
    final opener = await _open(tester, notes: _Notes());
    await _edit(tester, opener);
    final serving = find.byKey(const ValueKey('taste-card-note-serving'));
    expect(
      find.descendant(of: serving, matching: find.byType(EditableText)),
      findsNothing,
    );
    expect(
      find.descendant(of: serving, matching: find.text('선택해 주세요')),
      findsOneWidget,
    );
    await tester.ensureVisible(serving);
    await tester.tap(serving);
    await tester.pumpAndSettle();
    expect(find.text('마신 방식을 모두 골라 주세요'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(find.text('디캔터 사용(디캔팅)'));
    await tester.pump();
    await tester.tap(find.text('완료').last);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: serving, matching: find.text('디캔팅')),
      findsOneWidget,
    );
    expect(opener.dirty, isTrue);
  });

  testWidgets(
    'the note can clear its last saved three and answer only one axis again',
    (tester) async {
      final gateway = _Answers(
        stored: const {
          'sensory_revisit': ['revisit:unsure'],
          'sensory_nose_aroma': ['nose:unsure'],
          'sensory_palate_level': ['level:body:3:liked'],
        },
      );
      final answers = _answersEditor(gateway);
      addTearDown(answers.dispose);
      final opener = await _open(tester, notes: _Notes(), answers: answers);
      for (final (axis, level) in [('body', 3), ('finish_length', 3)]) {
        await _editWithAnswers(tester, opener);
        final selected = tester
            .widgetList<SensoryGaugeRow>(find.byType(SensoryGaugeRow))
            .where((row) => row.level != null)
            .map((row) => (row.gauge.axis, row.level));
        expect(selected, axis == 'body' ? [('body', 3)] : isEmpty);
        final step = find.byKey(ValueKey('gauge:$axis:$level'));
        await tester.ensureVisible(step);
        await tester.tap(step);
        await tester.pump();
        expect(opener.dirty, isTrue);
        final done = opener.done();
        await tester.pumpAndSettle();
        expect(await done, isTrue);
        expect(answers.answersOf('sensory_palate_level'), isEmpty);
      }
      expect(gateway.previews.first, {'sensory_palate_level': <String>[]});
      expect(gateway.previews.last, {
        'sensory_palate_level': <String>[],
        'sensory_finish_level': ['level:finish_length:3:liked'],
      });
    },
  );

  testWidgets('in edit mode 향, 맛 and 여운 are the questionnaire\'s own '
      'picker and gauges, set to the answers; 완료 keeps a change once', (
    tester,
  ) async {
    final gateway = _Answers();
    final answers = _answersEditor(gateway);
    addTearDown(answers.dispose);
    final opener = await _open(tester, notes: _Notes(), answers: answers);
    await _editWithAnswers(tester, opener);
    expect(find.byType(AromaPicker), findsOneWidget);
    // Every chip of the tab, with no 더보기.
    expect(
      tester.widget<AromaPicker>(find.byType(AromaPicker)).showAll,
      isTrue,
    );
    expect(find.byKey(const ValueKey('aroma-more:0')), findsNothing);
    // 당도 2, 산미 4, 바디 4, 탄닌 5, then the finish's two.
    expect(find.byType(SensoryGaugeRow), findsNWidgets(6));
    final sweetness = tester.widget<SensoryGaugeRow>(
      find.byType(SensoryGaugeRow).first,
    );
    expect(sweetness.level, 2);
    expect(opener.dirty, isFalse);
    final step = find.byKey(const ValueKey('gauge:sweetness:4'));
    await tester.ensureVisible(step);
    await tester.tap(step);
    await tester.pump();
    expect(opener.dirty, isTrue);
    expect(answers.hasPending, isFalse);
    final done = opener.done();
    await tester.pumpAndSettle();
    expect(await done, isTrue);
    expect(answers.hasPending, isTrue);
    expect(
      answers.answersOf('sensory_palate_level'),
      contains('level:sweetness:4:liked'),
    );
    // Sent when the card is shown or left, not by 완료 itself.
    expect(gateway.revisions, 0);
  });

  testWidgets('read, the aromas of the palate and the finish stand under '
      'their rows\' gauges, named by the questionnaire\'s words', (
    tester,
  ) async {
    final answers = _answersEditor(_Answers());
    addTearDown(answers.dispose);
    await _open(
      tester,
      notes: _Notes({
        'palate_aromas': ['vanilla', 'cherry'],
        'finish_aromas': ['smoke'],
      }),
      answers: answers,
    );
    // The words are read once the note holds such aromas.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    Finder within(String row, String text) => find.descendant(
      of: find.byKey(ValueKey<String>('taste-card-note-$row')),
      matching: find.text(text),
    );
    final words = questionnaireData('wine', 'red_wine').registry;
    for (final (row, key) in [
      ('palate-aromas', 'vanilla'),
      ('palate-aromas', 'cherry'),
      ('finish-aromas', 'smoke'),
    ]) {
      expect(within(row, words.aromaLabel(key)!), findsOneWidget);
    }
    expect(within('palate', '느낀 향'), findsOneWidget);
    expect(within('finish', '느낀 향'), findsOneWidget);
    // Nothing is corrected by reading.
    expect(answers.hasPending, isFalse);
  });

  testWidgets('a note with none shows no 느낀 향 and reads no words', (
    tester,
  ) async {
    final gateway = _Answers()..held = Completer<void>();
    final answers = _answersEditor(gateway);
    addTearDown(answers.dispose);
    await _open(tester, notes: _Notes(), answers: answers);
    expect(find.text('느낀 향'), findsNothing);
    expect(answers.questions, isNull);
  });

  testWidgets('in edit mode 맛과 질감 and 여운 have their gauges and 느낀 향 '
      'as tabs, opening on the note\'s aromas; 향 has none, and 완료 keeps '
      'them on the note, not as answers', (tester) async {
    final gateway = _Answers();
    final answers = _answersEditor(gateway);
    addTearDown(answers.dispose);
    final notes = _Notes({
      'palate_aromas': ['vanilla'],
    });
    final opener = await _open(tester, notes: notes, answers: answers);
    await _editWithAnswers(tester, opener);
    expect(find.byType(AromaPicker), findsOneWidget, reason: '향 alone');
    expect(find.byKey(const ValueKey('stage-tabs:palate')), findsOneWidget);
    expect(find.byKey(const ValueKey('stage-tabs:finish')), findsOneWidget);
    Future<void> tap(String key) async {
      final target = find.byKey(ValueKey<String>(key));
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    final [first, second] = aromaMenuFor(
      'wine',
      'red_wine',
    ).keys.where((key) => key != 'vanilla').take(2).toList();
    await tap('stage-tab:palate:aromas');
    await tap('aroma:palate:$first');
    await tap('stage-tab:finish:aromas');
    await tap('aroma:finish:$second');
    expect(opener.dirty, isTrue);
    late bool saved;
    await tester.runAsync(() async => saved = await opener.done());
    await tester.pumpAndSettle();
    expect(saved, isTrue);
    expect(notes.saves.single, {
      'palate_aromas': ['vanilla', first],
      'finish_aromas': [second],
    });
    expect(answers.hasPending, isFalse);
    expect(gateway.previews, isEmpty);
  });

  testWidgets('every aroma of the palate taken off clears it on the note', (
    tester,
  ) async {
    final answers = _answersEditor(_Answers());
    addTearDown(answers.dispose);
    final notes = _Notes({
      'palate_aromas': ['vanilla'],
    });
    final opener = await _open(tester, notes: notes, answers: answers);
    await _editWithAnswers(tester, opener);
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap(find.byKey(const ValueKey('stage-tab:palate:aromas')));
    final [group] = [
      for (final (index, group) in aromaMenuFor(
        'wine',
        'red_wine',
      ).groups.indexed)
        if (group.chips.any((aroma) => aroma.key == 'vanilla')) index,
    ];
    final palate = find.byKey(const ValueKey('stage-aromas:palate'));
    await tap(
      find.descendant(
        of: palate,
        matching: find.byKey(ValueKey('aroma-tab:$group')),
      ),
    );
    await tap(find.byKey(const ValueKey('aroma:palate:vanilla')));
    await tester.runAsync(() async => opener.done());
    await tester.pumpAndSettle();
    expect(notes.saves.single, {'palate_aromas': null});
  });

  testWidgets('leaving the form drops what was changed in it', (tester) async {
    final answers = _answersEditor(_Answers());
    addTearDown(answers.dispose);
    final opener = await _open(tester, notes: _Notes(), answers: answers);
    await _editWithAnswers(tester, opener);
    final step = find.byKey(const ValueKey('gauge:sweetness:4'));
    await tester.ensureVisible(step);
    await tester.tap(step);
    await tester.pump();
    opener.endEditing();
    await tester.pumpAndSettle();
    expect(answers.hasPending, isFalse);
    expect(find.byType(AromaPicker), findsNothing);
  });

  group('changes not kept by 완료 wait on the phone', () {
    late MemorySavedViews phone;
    KeptDraft kept() => KeptDraft(phone, 'note_draft-record');

    setUp(() => phone = MemorySavedViews());

    /// The app closed and opened again on the same card's note.
    Future<TasteCardNoteOpener> reopen(
      WidgetTester tester, {
      TasteCardAnswersEditor? answers,
    }) async {
      await tester.pumpWidget(const SizedBox());
      final opener = await _open(
        tester,
        notes: _Notes(_filled),
        answers: answers,
        kept: kept(),
      );
      answers == null
          ? await _edit(tester, opener)
          : await _editWithAnswers(tester, opener);
      return opener;
    }

    testWidgets('the form opens again on what was written, and back asks '
        'about it', (tester) async {
      final opener = await _open(tester, notes: _Notes(_filled), kept: kept());
      await _edit(tester, opener);
      await tester.enterText(_box('pairing'), '치즈');
      await tester.enterText(_box('price'), '32000');
      await tester.pump();

      final again = await reopen(tester);
      expect(_text(tester, 'pairing'), '치즈');
      expect(_text(tester, 'price'), '32,000');
      expect(_text(tester, 'companion_place'), '친구와 집에서');
      expect(again.dirty, isTrue);

      unawaited(again.back());
      await tester.pumpAndSettle();
      await tester.tap(find.text('그만두기'));
      await tester.pumpAndSettle();
      expect(await kept().read(), isNull);
      final third = await reopen(tester);
      expect(_text(tester, 'pairing'), '양갈비 스테이크');
      expect(third.dirty, isFalse);
    });

    testWidgets('완료 forgets what was kept', (tester) async {
      final opener = await _open(tester, notes: _Notes(_filled), kept: kept());
      await _edit(tester, opener);
      await tester.enterText(_box('pairing'), '치즈');
      await tester.pump();
      expect(await kept().read(), isNotNull);
      final done = opener.done();
      await tester.pumpAndSettle();
      expect(await done, isTrue);
      expect(await kept().read(), isNull);
    });

    testWidgets('changed answers come back too', (tester) async {
      final answers = _answersEditor(_Answers());
      addTearDown(answers.dispose);
      final opener = await _open(
        tester,
        notes: _Notes(_filled),
        answers: answers,
        kept: kept(),
      );
      await _editWithAnswers(tester, opener);
      final step = find.byKey(const ValueKey('gauge:sweetness:4'));
      await tester.ensureVisible(step);
      await tester.tap(step);
      await tester.pump();

      final again = await reopen(tester, answers: answers);
      final sweetness = tester.widget<SensoryGaugeRow>(
        find.byType(SensoryGaugeRow).first,
      );
      expect(sweetness.level, 4);
      expect(again.dirty, isTrue);
    });
  });

  testWidgets('수정 turns the whole note into one form', (tester) async {
    final opener = await _open(tester, notes: _Notes({..._filled, ..._priced}));
    await _edit(tester, opener);
    expect(opener.editing, isTrue);
    expect(find.byKey(const ValueKey('taste-card-note-form')), findsOneWidget);
    expect(_text(tester, 'purchased_on'), '2026.09.01');
    expect(_text(tester, 'price'), '89,000');
    expect(_text(tester, 'overall'), '진한 시라');
    expect(opener.dirty, isFalse);
    await tester.enterText(_box('pairing'), '치즈');
    await tester.pump();
    expect(opener.dirty, isTrue);
  });

  testWidgets('a wrong box stops 완료: one notice, edged in red and '
      'focused; writing in it clears its red', (tester) async {
    final notes = _Notes();
    final opener = await _open(tester, notes: notes);
    await _edit(tester, opener);
    // Only digits go in, and four make no day yet.
    await tester.enterText(_box('purchased_on'), '2026');
    // Leaving the box says nothing.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(_red(tester, 'purchased_on'), isFalse);
    final done = opener.done();
    await tester.pumpAndSettle();
    expect(await done, isFalse);
    expect(opener.editing, isTrue);
    expect(notes.saves, isEmpty);
    expect(find.text('정보를 올바르게 입력해 주세요.'), findsOneWidget);
    expect(_red(tester, 'purchased_on'), isTrue);
    expect(
      tester.widget<EditableText>(_box('purchased_on')).focusNode.hasFocus,
      isTrue,
    );
    await tester.enterText(_box('purchased_on'), '200115');
    await tester.pump();
    expect(_red(tester, 'purchased_on'), isFalse);
  });

  testWidgets('read, the stars show under the drink\'s line, a half for a '
      'half, with no number', (tester) async {
    await _open(tester, notes: _Notes({'rating': 4.5}));
    final stars = find.byKey(const ValueKey('taste-card-note-rating'));
    expect(stars, findsOneWidget);
    Finder icon(AppIconAsset star) =>
        find.descendant(of: stars, matching: findAppIcon(star));
    expect(icon(AppIconAsset.starFill), findsNWidgets(4));
    expect(icon(AppIconAsset.starHalf), findsOneWidget);
    expect(find.text('4.5'), findsNothing);
  });

  testWidgets('재음용 의사 reads in the questionnaire\'s words, and its sheet '
      'offers the questionnaire\'s answers in its order', (tester) async {
    // The card says 무난 for "would accept again", which the questionnaire
    // calls 애매함.
    final opener = await _open(tester, notes: _Notes());
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('taste-card-note-revisit')),
        matching: find.text('애매함'),
      ),
      findsOneWidget,
    );
    expect(find.text('무난'), findsNothing);
    final answers = _answersEditor(_Answers());
    addTearDown(answers.dispose);
    final withAnswers = await _open(tester, notes: _Notes(), answers: answers);
    await _editWithAnswers(tester, withAnswers);
    final box = find.byKey(const ValueKey('taste-card-note-revisit'));
    await tester.ensureVisible(box);
    await tester.tap(box);
    await tester.pumpAndSettle();
    final labels = [
      for (final (_, label) in RevisitQuestion.recordOptions) label,
    ];
    expect(labels, ['있음', '애매함', '없음']);
    final tops = [
      for (final label in labels) tester.getTopLeft(find.text(label).last).dx,
    ];
    expect(tops, orderedEquals([...tops]..sort()));
    expect(opener.editing, isFalse);
  });

  testWidgets('a skip has no selected chip and can become an explicit 애매함', (
    tester,
  ) async {
    final box = find.byKey(const ValueKey('taste-card-note-revisit'));
    for (final word in ['애매해요', '모르겠음']) {
      await _open(tester, notes: _Notes(), revisit: word);
      expect(
        find.descendant(of: box, matching: find.text('건너뜀')),
        findsOneWidget,
      );
    }
    final gateway = _Answers(revisit: 'revisit:unsure');
    final answers = _answersEditor(gateway);
    addTearDown(answers.dispose);
    final opener = await _open(
      tester,
      notes: _Notes(),
      answers: answers,
      revisit: '애매해요',
    );
    await _editWithAnswers(tester, opener);
    await tester.ensureVisible(box);
    await tester.tap(box);
    await tester.pumpAndSettle();
    final middle = find.byKey(
      const ValueKey('taste-card-note-option-revisit-wouldAcceptAgain'),
    );
    final label = tester.widget<Text>(
      find.descendant(of: middle, matching: find.byType(Text)),
    );
    expect(label.style?.fontWeight, isNot(FontWeight.w700));
    await tester.tap(middle);
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('taste-card-note-revisit-done')),
    );
    await tester.pumpAndSettle();
    expect(opener.dirty, isTrue);
    final done = opener.done();
    await tester.pumpAndSettle();
    expect(await done, isTrue);
    expect(gateway.previews.single, {
      'sensory_revisit': ['revisit:wouldAcceptAgain'],
    });
    await _editWithAnswers(tester, opener);
    expect(
      find.descendant(of: box, matching: find.text('애매함')),
      findsOneWidget,
    );
  });

  for (final (intent, label) in [
    ('unsure', '건너뜀'),
    ('unknown', '건너뜀'),
    ('wouldAcceptAgain', '애매함'),
  ]) {
    testWidgets('cancel and memo edits preserve $intent', (tester) async {
      final gateway = _Answers(revisit: 'revisit:$intent');
      final answers = _answersEditor(gateway);
      addTearDown(answers.dispose);
      final notes = _Notes();
      final opener = await _open(
        tester,
        notes: notes,
        answers: answers,
        revisit: intent == 'unsure' ? '애매해요' : null,
      );
      final box = find.byKey(const ValueKey('taste-card-note-revisit'));
      await _editWithAnswers(tester, opener);
      await tester.ensureVisible(box);
      await tester.tap(box);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('taste-card-note-option-revisit-wantAgain')),
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(opener.dirty, isFalse);
      await opener.back();
      await tester.pumpAndSettle();
      await _editWithAnswers(tester, opener);
      await tester.enterText(_box('overall'), '메모만');
      await tester.runAsync(() => opener.done());
      await tester.pumpAndSettle();
      expect(notes.saves.single, {'memo': '메모만'});
      expect(answers.hasPending, isFalse);
      expect(gateway.previews, isEmpty);
      await _editWithAnswers(tester, opener);
      expect(
        find.descendant(of: box, matching: find.text(label)),
        findsOneWidget,
      );
      expect(answers.answersOf('sensory_revisit'), ['revisit:$intent']);
    });
  }

  // The app draws every screen at appTextScale, whatever the phone says.
  for (final scale in [1.0, appTextScale]) {
    testWidgets('read at text scale $scale: long aroma names stay whole on '
        'one line, and a gauge\'s end words stay inside the bar', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final notes = _Notes();
      // Narrow, as the smallest phones are, so long names are tested.
      const names = ['블랙베리', '오크', '라즈베리', '바닐라', '장미'];
      await _open(tester, notes: notes, width: 360, nose: names);
      expect(tester.takeException(), isNull);
      // At their own widths, left to right: a line holds what fits, four at
      // most, and nothing reaches past the line.
      Rect rect(String name) =>
          tester.getRect(find.textContaining(name, findRichText: true).first);
      final lines = <double, List<Rect>>{};
      for (final name in names) {
        lines.putIfAbsent(rect(name).top, () => <Rect>[]).add(rect(name));
      }
      final right = tester
          .getRect(find.byKey(const ValueKey('taste-card-note-nose')))
          .right;
      for (final line in lines.values) {
        expect(line.length, lessThanOrEqualTo(4));
        for (final item in line) {
          expect(item.right, lessThanOrEqualTo(right));
        }
      }
      expect(lines.values.first.length, greaterThan(1));
      // Every aroma name is drawn on one line.
      for (final name in names) {
        final found = find.textContaining(name, findRichText: true);
        if (found.evaluate().isEmpty) continue;
        final painted = tester.renderObject<RenderParagraph>(found.first);
        expect(painted.size.height, lessThan(30 * scale), reason: name);
        expect(painted.didExceedMaxLines, isFalse, reason: name);
      }
      // The end words of the long finish gauge stay within its bar.
      final bar = find.byKey(const ValueKey('taste-card-note-step-끝맛의 인상'));
      final barRect = tester.getRect(bar);
      for (final word in ['드라이·\u200B미네랄', '과실·\u200B오크 풍미']) {
        final rect = tester.getRect(find.text(word));
        expect(
          rect.left,
          greaterThanOrEqualTo(barRect.left - .5),
          reason: word,
        );
        expect(rect.right, lessThanOrEqualTo(barRect.right + .5), reason: word);
      }
    });
  }

  testWidgets('aroma names that fit share a line, four at most', (
    tester,
  ) async {
    const names = ['블랙베리', '오크', '라즈베리', '바닐라', '장미'];
    await _open(tester, notes: _Notes(), width: 800, nose: names);
    double top(String name) => tester
        .getTopLeft(find.textContaining(name, findRichText: true).first)
        .dy;
    for (final name in names.take(4)) {
      expect(top(name), top(names.first), reason: name);
    }
    expect(top(names.last), greaterThan(top(names.first)));
  });

  testWidgets('no rating, unmarked stars when read', (tester) async {
    await _open(tester, notes: _Notes());
    final stars = find.byKey(const ValueKey('taste-card-note-rating'));
    expect(stars, findsOneWidget);
    expect(
      find.descendant(of: stars, matching: findAppIcon(AppIconAsset.starFill)),
      findsNothing,
    );
  });

  testWidgets('in edit mode the rating is a number box: 3.50 is kept as '
      '3.5, emptied it clears', (tester) async {
    final notes = _Notes({'rating': 2});
    final opener = await _open(tester, notes: notes);
    await _edit(tester, opener);
    expect(findAppIcon(AppIconAsset.starFill), findsNothing);
    expect(_text(tester, 'rating'), '2.0');
    await tester.enterText(_box('rating'), '3.50');
    final saved = opener.done();
    await tester.pumpAndSettle();
    expect(await saved, isTrue);
    expect(notes.saves.single, {'rating': 3.5});
    // Read again: the stars, a half for the half.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('taste-card-note-rating')),
        matching: findAppIcon(AppIconAsset.starHalf),
      ),
      findsOneWidget,
    );
    await _edit(tester, opener);
    await tester.enterText(_box('rating'), '');
    final cleared = opener.done();
    await tester.pumpAndSettle();
    expect(await cleared, isTrue);
    expect(notes.saves.last, {'rating': null});
  });

  testWidgets('a rating past 5 is wrong at 완료, and the topmost wrong box is '
      'focused', (tester) async {
    final notes = _Notes();
    final opener = await _open(tester, notes: notes);
    await _edit(tester, opener);
    await tester.enterText(_box('rating'), '6');
    await tester.enterText(_box('purchased_on'), '2026');
    final done = opener.done();
    await tester.pumpAndSettle();
    expect(await done, isFalse);
    expect(notes.saves, isEmpty);
    expect(find.text('정보를 올바르게 입력해 주세요.'), findsOneWidget);
    expect(_red(tester, 'rating'), isTrue);
    expect(_red(tester, 'purchased_on'), isTrue);
    expect(
      tester.widget<EditableText>(_box('rating')).focusNode.hasFocus,
      isTrue,
    );
  });

  testWidgets('the form has no 마신 날짜 and hints at what each box takes', (
    tester,
  ) async {
    final opener = await _open(tester, notes: _Notes());
    await _edit(tester, opener);
    expect(find.text('마신 날짜'), findsNothing);
    for (final hint in [
      '20260901',
      '3.5',
      '50,000',
      '와인샵',
      '친구와 집에서',
      '스테이크, 치즈',
      '선택해 주세요',
    ]) {
      expect(find.text(hint), findsWidgets, reason: hint);
    }
    expect(find.textContaining('예)'), findsNothing);
  });

  testWidgets('the day takes the birth date\'s rule: digits that can make a '
      'day, six or eight written out as the day once left; stars are rounded '
      'to a half', (tester) async {
    final opener = await _open(tester, notes: _Notes());
    await _edit(tester, opener);
    String shown(String box) =>
        tester.widget<EditableText>(_box(box)).controller.text;
    Future<void> leave() async {
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
    }

    await tester.enterText(_box('purchased_on'), '2609');
    await tester.enterText(_box('purchased_on'), '26093');
    await tester.enterText(_box('purchased_on'), '260932');
    expect(shown('purchased_on'), '26093');
    await tester.enterText(_box('purchased_on'), '2a');
    expect(shown('purchased_on'), '26093');
    await tester.enterText(_box('purchased_on'), '260901');
    await leave();
    expect(shown('purchased_on'), '2026.09.01');
    await tester.enterText(_box('purchased_on'), '20250901');
    await leave();
    expect(shown('purchased_on'), '2025.09.01');

    await tester.enterText(_box('rating'), '3.2');
    await leave();
    expect(shown('rating'), '3.0');
    await tester.enterText(_box('rating'), '3.3');
    await leave();
    expect(shown('rating'), '3.5');
  });

  testWidgets('완료 keeps everything at once and the note is read again', (
    tester,
  ) async {
    final notes = _Notes();
    final opener = await _open(tester, notes: notes);
    await _edit(tester, opener);
    await tester.enterText(_box('purchased_on'), '200115');
    await tester.enterText(_box('pairing'), ' 양갈비 ');
    await tester.enterText(_box('price'), '80000');
    expect(_text(tester, 'price'), '80,000');
    await tester.enterText(_box('purchase-place'), '와인샵');
    await tester.enterText(_box('overall'), '또 마실래요');
    late bool saved;
    await tester.runAsync(() async => saved = await opener.done());
    await tester.pumpAndSettle();
    expect(saved, isTrue);
    // One save of the one note: the price and the 총평 are its fields.
    expect(notes.saves.single, {
      'purchased_on': '2020-01-15',
      'pairing': '양갈비',
      'price_won': 80000,
      'purchase_place': '와인샵',
      'memo': '또 마실래요',
    });
    expect(opener.editing, isFalse);
    expect(find.byKey(const ValueKey('taste-card-note-form')), findsNothing);
    expect(find.text('2020.01.15'), findsOneWidget);
    expect(find.text('수정한 내용을 저장했어요.'), findsOneWidget);
  });

  testWidgets('a wine\'s note keeps its 빈티지: NV first, 빈티지 opens the '
      'year box, and the year is kept and read back', (tester) async {
    final notes = _Notes();
    final opener = await _open(tester, notes: notes);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('taste-card-note-vintage')),
        matching: find.text('NV'),
      ),
      findsOneWidget,
    );
    await _edit(tester, opener);
    final yearBox = find.byKey(const ValueKey('taste-card-note-vintage-year'));
    expect(yearBox, findsNothing);
    await tester.tap(
      find.byKey(const ValueKey('taste-card-note-vintage-choice')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: yearBox, matching: find.byType(EditableText)),
      '2018',
    );
    await tester.runAsync(() => opener.done());
    await tester.pumpAndSettle();
    expect(notes.saves.single, {'vintage_year': 2018});
    final cell = find.byKey(const ValueKey('taste-card-note-vintage'));
    expect(
      find.descendant(of: cell, matching: find.text('2018')),
      findsOneWidget,
    );
  });

  testWidgets('a kept year opens on 빈티지, and NV clears it', (tester) async {
    final notes = _Notes({'vintage_year': 2018});
    final opener = await _open(tester, notes: notes);
    await _edit(tester, opener);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('taste-card-note-vintage-year')),
        matching: find.text('2018'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('taste-card-note-nv')));
    await tester.pumpAndSettle();
    await tester.runAsync(() => opener.done());
    await tester.pumpAndSettle();
    expect(notes.saves.single, {'vintage_year': null});
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('taste-card-note-vintage')),
        matching: find.text('NV'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a year that cannot be one stops 완료', (tester) async {
    final notes = _Notes();
    final opener = await _open(tester, notes: notes);
    await _edit(tester, opener);
    await tester.tap(
      find.byKey(const ValueKey('taste-card-note-vintage-choice')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('taste-card-note-vintage-year')),
        matching: find.byType(EditableText),
      ),
      '201',
    );
    late bool saved;
    await tester.runAsync(() async => saved = await opener.done());
    await tester.pumpAndSettle();
    expect(saved, isFalse);
    expect(notes.saves, isEmpty);
    expect(find.text('정보를 올바르게 입력해 주세요.'), findsOneWidget);
  });

  testWidgets('a note of a drink other than wine has no 빈티지', (tester) async {
    final opener = await _open(tester, notes: _Notes(), category: 'whisky');
    await _edit(tester, opener);
    expect(find.byKey(const ValueKey('taste-card-note-nv')), findsNothing);
  });

  testWidgets('a save that fails keeps the form and says so', (tester) async {
    final notes = _Notes()..fail = true;
    final opener = await _open(tester, notes: notes);
    await _edit(tester, opener);
    await tester.enterText(_box('pairing'), '치즈');
    late bool saved;
    await tester.runAsync(() async => saved = await opener.done());
    await tester.pumpAndSettle();
    expect(saved, isFalse);
    expect(opener.editing, isTrue);
    expect(find.text('테이스팅 노트를 저장하지 못했어요.'), findsOneWidget);
    expect(find.byKey(const ValueKey('taste-card-note-form')), findsOneWidget);
  });

  group('what the note opens with', () {
    final form = find.byKey(const ValueKey('taste-card-note-form'));
    final readFailed = find.byKey(
      const ValueKey('taste-card-note-read-failed'),
    );
    const notRead = '테이스팅 노트를 불러오지 못했어요. 다시 시도해 주세요.';
    Finder noticeRetry() => find.descendant(
      of: find.byType(SnackBar),
      matching: find.text('다시 시도'),
    );

    testWidgets('entries that cannot be read are said so, and the form does '
        'not open blank over them', (tester) async {
      final notes = _Notes(_filled)..loadFailure = Exception('offline');
      final opener = await _open(tester, notes: notes);
      expect(readFailed, findsOneWidget);
      expect(find.text('친구와 집에서'), findsNothing);

      await _edit(tester, opener);
      expect(form, findsNothing);
      expect(opener.editing, isFalse);
      expect(find.text(notRead), findsNWidgets(2));

      // 다시 시도 on the notice opens the form with what is stored.
      notes.loadFailure = null;
      await tester.tap(noticeRetry());
      await tester.pumpAndSettle();
      expect(form, findsOneWidget);
      expect(_text(tester, 'companion_place'), '친구와 집에서');
      expect(_text(tester, 'overall'), '진한 시라');
    });

    testWidgets('a 총평 or price that cannot be read is said so on the note, '
        'and its 다시 시도 reads it again', (tester) async {
      final notes = _Notes({..._filled, ..._priced})
        ..loadFailure = Exception('offline');
      final opener = await _open(tester, notes: notes);
      expect(readFailed, findsOneWidget);
      expect(find.textContaining('진한 시라'), findsNothing);

      await _edit(tester, opener);
      expect(form, findsNothing);

      notes.loadFailure = null;
      await tester.tap(
        find.descendant(of: readFailed, matching: find.text('다시 시도')),
      );
      await tester.pumpAndSettle();
      expect(readFailed, findsNothing);
      expect(find.textContaining('진한 시라'), findsOneWidget);
      expect(find.text('89,000원'), findsOneWidget);
    });

    testWidgets('answers that cannot be read keep the form closed until '
        '다시 시도 reads them', (tester) async {
      addTearDown(captureErrorReports((_, _, _) {}));
      final gateway = _Answers()..loadFailure = Exception('offline');
      final answers = _answersEditor(gateway);
      addTearDown(answers.dispose);
      final opener = await _open(tester, notes: _Notes(), answers: answers);
      await _editWithAnswers(tester, opener);
      expect(form, findsNothing);
      expect(find.text(notRead), findsOneWidget);

      gateway.loadFailure = null;
      await tester.tap(noticeRetry());
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(form, findsOneWidget);
      expect(find.byType(AromaPicker), findsOneWidget);
    });

    testWidgets('a spinner stands over the note while the form waits for '
        'what it opens with', (tester) async {
      final gateway = _Answers()..held = Completer<void>();
      final answers = _answersEditor(gateway);
      addTearDown(answers.dispose);
      final opener = await _open(tester, notes: _Notes(), answers: answers);
      opener.open(TasteCardNoteSlot.edit);
      await tester.pump();
      expect(find.byKey(const ValueKey('taste-card-leave-held')), findsOne);
      expect(form, findsNothing);

      gateway.held!.complete();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('taste-card-leave-held')), findsNothing);
      expect(form, findsOneWidget);
    });
  });

  testWidgets('while 완료 keeps the form it takes no touch and no second 완료', (
    tester,
  ) async {
    final notes = _Notes()..held = Completer<void>();
    final opener = await _open(tester, notes: notes);
    await _edit(tester, opener);
    await tester.enterText(_box('pairing'), '치즈');
    final first = opener.done();
    await tester.pump();
    expect(opener.saving, isTrue);
    expect(
      tester
          .widgetList<AbsorbPointer>(
            find.ancestor(
              of: find.byKey(const ValueKey('taste-card-note-form')),
              matching: find.byType(AbsorbPointer),
            ),
          )
          .any((pointer) => pointer.absorbing),
      isTrue,
    );
    expect(await opener.done(), isFalse);

    notes.held!.complete();
    await tester.pumpAndSettle();
    expect(await first, isTrue);
    expect(notes.saves, hasLength(1));
    expect(opener.saving, isFalse);
  });

  testWidgets('a 재음용 의사 that cannot be changed is not drawn as a choice', (
    tester,
  ) async {
    final opener = await _open(tester, notes: _Notes());
    await _edit(tester, opener);
    final revisit = find.byKey(const ValueKey('taste-card-note-revisit'));
    expect(revisit, findsOneWidget);
    expect(
      find.descendant(of: revisit, matching: findAppIcon(AppIconAsset.expand)),
      findsNothing,
    );
  });

  testWidgets('a card that could not be written again offers 다시 시도 on the '
      'card tab', (tester) async {
    addTearDown(captureErrorReports((_, _, _) {}));
    final gateway = _Answers();
    final answers = _answersEditor(gateway);
    addTearDown(answers.dispose);
    final opener = await _open(tester, notes: _Notes(), answers: answers);
    await _editWithAnswers(tester, opener);
    final step = find.byKey(const ValueKey('gauge:sweetness:4'));
    await tester.ensureVisible(step);
    await tester.tap(step);
    await tester.pump();
    final done = opener.done();
    await tester.pumpAndSettle();
    expect(await done, isTrue);

    await _toTab(tester, 'card');
    expect(gateway.revisions, 1);
    expect(find.text('고친 답을 반영하지 못했어요. 다시 시도해 주세요.'), findsOneWidget);

    await tester.tap(
      find.descendant(of: find.byType(SnackBar), matching: find.text('다시 시도')),
    );
    await tester.pumpAndSettle();
    expect(gateway.revisions, 2);
  });

  testWidgets('the 기록 tab shows 구매 정보 only on a priced record', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: HistoryDayCard(
              title: '11월 8일',
              records: <HistoryRecord>[
                _record(
                  'a',
                  price: const RecordPrice(amount: 38000, place: '와인샵'),
                ),
                _record('b'),
              ],
              onOpenCard: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Under 구매 정보, the price and the place; nothing on the other.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('history-record-facts-a')),
        matching: find.text('38,000원 · 와인샵'),
      ),
      findsOneWidget,
    );
    expect(find.text('구매 정보'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('history-record-facts-b')),
      findsNothing,
    );
    expect(find.textContaining('+ 입력'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
