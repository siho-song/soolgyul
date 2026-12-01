import '../../../core/contract/api.g.dart';

export '../../../core/contract/api.g.dart'
    show TastingNote, TastingNotePatch, ToSet;

/// What a signed-in user adds to a record on its 테이스팅 노트 tab, after
/// the record exists: the things the questions do not ask. Each is
/// optional.
abstract interface class TastingNoteGateway {
  /// The record's note; every field empty where nothing was written.
  Future<TastingNote> load(String recordId);

  /// Sets the fields [patch] names and leaves the others as they are;
  /// returns the note as the server kept it.
  Future<TastingNote> save(String recordId, TastingNotePatch patch);
}

class TastingNoteException implements Exception {
  const TastingNoteException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// The look a card's note group is saved under ([field], as the card names
/// it): the colour or the texture.
String? chosenLook(TastingNote note, String field) => switch (field) {
  'appearance' => note.appearance,
  'appearance_texture' => note.appearanceTexture,
  _ => null,
};
