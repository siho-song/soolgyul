import 'package:flutter/widgets.dart';

import '../../data/record_price.dart';
import '../../data/tasting_note_gateway.dart';
import 'tasting_note_editor.dart';

/// The price, and where it was bought, of the record a saved card shows,
/// as its tasting note holds them: the card's header line and its note
/// show the same, and the note's form writes them. It reads nothing of its
/// own.
class RecordPriceEditor extends ChangeNotifier {
  RecordPriceEditor({required this.note}) {
    note.addListener(notifyListeners);
  }

  /// The record's tasting note, read once for the whole card.
  final TastingNoteEditor note;

  /// The stored price; null without one or before the note has been read.
  RecordPrice? get price => switch (note.note) {
    TastingNote(priceWon: null, purchasePlace: null) || null => null,
    final kept => RecordPrice(amount: kept.priceWon, place: kept.purchasePlace),
  };

  /// Whether the note's first read has ended, read or failed: until then
  /// the card shows no price line, so a stored price never flashes as
  /// empty.
  bool get settled => note.readEnded;

  @override
  void dispose() {
    note.removeListener(notifyListeners);
    super.dispose();
  }
}
