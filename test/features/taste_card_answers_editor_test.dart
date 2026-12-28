import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_answers_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_note_view_data.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_result.dart';
import 'package:soolgyul/src/features/taste_card/presentation/widgets/taste_card_answers_editor.dart';

import '../support/sensory_fixtures.dart';

TasteCardNoteViewData _note(String aroma) => TasteCardNoteViewData(
  nose: [
    TasteCardNoteGroupViewData(
      label: '마음에 들었어요',
      marks: [TasteCardNoteMarkViewData(label: aroma)],
    ),
  ],
  balance: const [],
  texture: const [],
);

/// The server's answers, holding each note it is asked for until told.
class _Server implements TasteCardAnswersGateway {
  final asked = <Map<String, List<String>>>[];
  final notes = <Completer<TasteCardNoteViewData?>>[];

  @override
  Future<TasteCardNoteViewData?> previewNote(
    String resultId,
    Map<String, List<String>> answers, {
    Map<String, Map<String, bool>> touched = const {},
  }) {
    asked.add(answers);
    notes.add(Completer());
    return notes.last.future;
  }

  @override
  Future<TasteCardAnswers> loadAnswers(String resultId) async =>
      const TasteCardAnswers(
        revisable: true,
        answers: {
          'sensory_nose_aroma': ['aroma:nose:cherry:liked'],
        },
      );

  @override
  Future<TasteCardResult> reviseAnswers(
    String resultId,
    Map<String, List<String>> answers, {
    Map<String, Map<String, bool>> touched = const {},
  }) => throw UnimplementedError();

  @override
  Future<TasteCardResult> fetchOwnedResult(String resultId) =>
      throw UnimplementedError();
}

// While a correction waits to be sent, the note shows what the server says
// the card's note would be with it; the app draws nothing of its own.
void main() {
  test('a kept correction shows the server\'s note of it; a later one '
      'replaces it, and none shows the card\'s own', () async {
    final server = _Server();
    final editor = TasteCardAnswersEditor(
      resultId: 'result',
      gateway: server,
      loadQuestions: () async => questionnaireData('wine', 'red_wine'),
    );
    addTearDown(editor.dispose);
    final card = _note('체리');

    editor.keep({
      'sensory_nose_aroma': ['aroma:nose:oak:liked'],
    });
    expect(server.asked.single, {
      'sensory_nose_aroma': ['aroma:nose:oak:liked'],
    });
    // Until the server has said, the card's note stays.
    expect(editor.redrawn(card), same(card));

    editor.keep({
      'sensory_nose_aroma': ['aroma:nose:plum:liked'],
    });
    server.notes.last.complete(_note('자두'));
    // The answer to the older correction comes after: it is dropped.
    server.notes.first.complete(_note('오크'));
    await pumpEventQueue();
    expect(editor.redrawn(card).nose.single.marks.single.label, '자두');

    editor.discard();
    expect(editor.redrawn(card), same(card));
  });

  test('a preview that fails leaves the card\'s note', () async {
    final server = _Server();
    final editor = TasteCardAnswersEditor(
      resultId: 'result',
      gateway: server,
      loadQuestions: () async => questionnaireData('wine', 'red_wine'),
    );
    addTearDown(editor.dispose);
    final card = _note('체리');
    editor.keep({
      'sensory_nose_aroma': ['aroma:nose:oak:liked'],
    });
    server.notes.single.completeError(StateError('offline'));
    await pumpEventQueue();
    expect(editor.redrawn(card), same(card));
    expect(editor.hasPending, isTrue);
  });
}
