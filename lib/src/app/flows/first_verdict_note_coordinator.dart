import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/errors/error_report.dart';
import '../../features/taste_fit/presentation/first_verdict_note.dart';
import 'app_gateways.dart';
import 'flow_host.dart';

/// Shows the note that more records sharpen the verdict, once per account,
/// over the first page that shows a member with a record their verdicts:
/// the web's ranking opened in the app, or a bottle's fit after their first
/// record in the app. Without [AppGateways.firstVerdictNote] nobody sees it.
class FirstVerdictNoteCoordinator {
  FirstVerdictNoteCoordinator(
    this._host,
    this._gateways, {
    required this.cardCount,
    this.now = DateTime.now,
    this.settle = const Duration(milliseconds: 1500),
  });

  final FlowHost _host;
  final AppGateways _gateways;

  /// The member's cards, read fresh; `null` without a reader.
  final Future<int?> Function() cardCount;
  final DateTime Function() now;

  /// How long the verdict stays alone on screen before the note comes up.
  final Duration settle;

  /// Until when a notice is on screen; the note waits for it to go.
  DateTime? _noticeUntil;

  /// The page that reported last: only it may show the note.
  BuildContext? _latest;
  bool _showing = false;
  bool _justShown = false;

  /// A notice (a snack bar, up for four seconds) is going up now.
  void noticeShown({Duration lasting = const Duration(milliseconds: 4500)}) {
    _noticeUntil = now().add(lasting);
  }

  /// Whether the note came up since this was last asked: the moment it
  /// took asks nothing more of the member.
  bool takeJustShown() {
    final shown = _justShown;
    _justShown = false;
    return shown;
  }

  /// A verdict is on screen in [page]: shows the note over it when the
  /// member has a record and has not seen the note, once the verdict has
  /// been on screen a moment and the page is still the one in front.
  Future<void> verdictShown(BuildContext page) async {
    final memory = _gateways.firstVerdictNote;
    if (memory == null || _gateways.isWeb || _showing) return;
    _latest = page;
    var mine = false;
    try {
      if (await memory.shown() != false) return;
      final cards = await cardCount();
      if (cards == null || cards < 1) return;
      final noticeLeft = _noticeUntil?.difference(now()) ?? Duration.zero;
      await Future<void>.delayed(noticeLeft > settle ? noticeLeft : settle);
      if (!page.mounted || !_host.mounted) return;
      if (!identical(_latest, page) || _showing) return;
      if (ModalRoute.of(page)?.isCurrent == false) return;
      // Read again: another page may have shown it meanwhile.
      if (await memory.shown() != false || !page.mounted) return;
      _showing = mine = true;
      _justShown = true;
      await memory.rememberShown();
      if (page.mounted) await showFirstVerdictNoteSheet(page);
    } catch (error, stack) {
      reportError(error, stack, where: 'first verdict note');
    } finally {
      if (mine) _showing = false;
    }
  }
}
