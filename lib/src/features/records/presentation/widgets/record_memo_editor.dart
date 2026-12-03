import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../../widgets/app_sheet.dart';
import '../../../../widgets/app_snack_bar.dart';
import '../../data/tasting_note_gateway.dart';
import 'record_memo_sheet.dart';
import 'tasting_note_editor.dart';

/// The 총평 of the record a saved card shows, written on its tasting note;
/// the card's ⋮ menu leads there. The 기록 tab shows it too. It is the
/// tasting note's own, read once for the whole card.
class RecordMemoEditor extends ChangeNotifier {
  RecordMemoEditor({required this.note}) {
    note.addListener(notifyListeners);
  }

  /// The record's tasting note.
  final TastingNoteEditor note;

  /// The stored memo, blank without one; null until it has been read.
  String? get memo => switch (note.note) {
    final kept? => (kept.memo ?? '').trim(),
    null => null,
  };

  /// Reads the memo when it has not been read; false when it could not be.
  Future<bool> load() => note.read();

  /// What the memo failed to be read with, while it is not read and no
  /// read is on its way; null otherwise.
  Object? get loadError => note.loadError;

  /// Reads the memo again after a failed read.
  void reload() => note.reload();

  /// Reads the memo when it has not been read; gives what that failed
  /// with, or null once it is read.
  Future<Object?> ensureRead() => note.ensureRead();

  /// Opens the sheet, named [title], filled with the stored memo, reading
  /// it first when it has not been read. The sheet stays open while its memo is stored: it
  /// closes once the memo is saved, which a notice then says.
  Future<void> edit(BuildContext context, {String title = '총평'}) async {
    if (!context.mounted) return;
    if (!await load()) {
      if (context.mounted) {
        showAppSnackBar(context, failureLine(note.readError, _loadFailure));
      }
      return;
    }
    if (!context.mounted) return;
    var sheetOpen = true;
    await showAppSheet<void>(
      context: context,
      builder: (_) => RecordMemoSheet(
        title: title,
        initial: memo ?? '',
        maxLength: TastingNote.memoMaxLength,
        hintText: '예) 첫맛은 강렬했는데 은은한 단맛이 남아 좋았어요.',
        onSave: (memo) async {
          final failure = await _save(context, memo);
          // A sheet closed while its memo was on the way cannot say so.
          if (failure != null && !sheetOpen && context.mounted) {
            showAppSnackBar(context, failure);
          }
          return failure;
        },
      ),
    );
    sheetOpen = false;
  }

  /// Stores [memo] and says it was saved; an unchanged memo is not sent.
  /// Returns what went wrong, or null.
  Future<String?> _save(BuildContext context, String text) async {
    final trimmed = text.trim();
    if (trimmed == (memo ?? '')) return null;
    final failure = await note.save(
      // A blank memo clears it.
      TastingNotePatch(memo: ToSet(trimmed)),
      failed: '총평을 저장하지 못했어요. 다시 시도해 주세요.',
      readFailed: _loadFailure,
    );
    if (failure != null) return failure;
    if (context.mounted) {
      showAppSnackBar(
        context,
        trimmed.isEmpty ? '총평을 지웠어요.' : '총평을 저장했어요.',
        success: true,
      );
    }
    return null;
  }

  static const _loadFailure = '총평을 불러오지 못했어요. 다시 시도해 주세요.';

  @override
  void dispose() {
    note.removeListener(notifyListeners);
    super.dispose();
  }
}
