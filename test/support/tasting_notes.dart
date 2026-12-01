import 'package:soolgyul/src/features/records/data/tasting_note_gateway.dart';

/// A note from the fields given in the contract's wire form, the rest
/// empty.
TastingNote noteOf([Map<String, Object?> fields = const {}]) =>
    TastingNote.fromJson(<String, Object?>{
      for (final key in const [
        'appearance',
        'appearance_texture',
        'aroma_memo',
        'palate_memo',
        'finish_memo',
        'pairing',
        'companion_place',
        'rating',
        'purchased_on',
        'price_won',
        'purchase_place',
        'memo',
      ])
        key: null,
      'serving': const <String>[],
      ...fields,
    });

/// Keeps each record's note as the server would, in the wire form, and
/// gives it back; [saved] holds what was sent.
class FakeTastingNotes implements TastingNoteGateway {
  FakeTastingNotes([Map<String, Object?>? stored, this.fails = false])
    : stored = {...?stored};

  final Map<String, Object?> stored;
  final saves = <Map<String, Object?>>[];
  final saved = <String, Map<String, Object?>>{};
  bool fails;

  @override
  Future<TastingNote> load(String recordId) async =>
      noteOf({...stored, ...?saved[recordId]});

  @override
  Future<TastingNote> save(String recordId, TastingNotePatch patch) async {
    if (fails) throw const TastingNoteException('테이스팅 노트를 저장하지 못했어요.');
    final sent = patch.toJson();
    saves.add(sent);
    saved[recordId] = {...?saved[recordId], ...sent};
    return load(recordId);
  }
}
