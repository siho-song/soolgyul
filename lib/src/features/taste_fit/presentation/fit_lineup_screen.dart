import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../widgets/app_state_view.dart';
import '../data/taste_fit_gateway.dart';
import 'label_results_screen.dart';
import 'taste_fit_search_screen.dart'
    show TasteFitSelection, tasteFitJudgeFailedMessage;

/// 위스키 · 마트 5~10만 원대: what a lineup's page is called.
String fitLineupTitle(LineupCard lineup) =>
    '${lineup.kind.label} · ${lineup.note}';

/// A lineup with no bottle to show, which the home lists no card for.
const String fitLineupNoneTitle = '아직 준비 중인 리스트예요';
const String fitLineupNoneNote = '금방 채워 넣을게요.';

/// Opens the 인기 라인업 [lineup] over the page, its bottles as the server
/// judged them for the member. With a guess among them the page has the
/// 확인 and 추측 tabs of a scan's list; with none it is one ranked list
/// and no tabs. There is no 미확인: every bottle is judged or guessed. A
/// bottle opens its fit page through [onSelect].
Future<void> openFitLineup(
  BuildContext context, {
  required LineupCard lineup,
  required TasteFitGateway gateway,
  required ValueChanged<TasteFitSelection> onSelect,
}) => Navigator.of(context).push<void>(
  // From the side, as a page on the way: the iPhone's swipe goes back.
  MaterialPageRoute<void>(
    builder: (_) =>
        FitLineupResults(lineup: lineup, gateway: gateway, onSelect: onSelect),
  ),
);

class FitLineupResults extends StatefulWidget {
  const FitLineupResults({
    required this.lineup,
    required this.gateway,
    required this.onSelect,
    super.key,
  });

  final LineupCard lineup;
  final TasteFitGateway gateway;
  final ValueChanged<TasteFitSelection> onSelect;

  @override
  State<FitLineupResults> createState() => _FitLineupResultsState();
}

class _FitLineupResultsState extends State<FitLineupResults> {
  LineupFitView? _list;

  /// What reading the list failed with: the page says so with the retry.
  TasteFitGatewayException? _failure;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  void _retry() {
    setState(() => _failure = null);
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final list = await widget.gateway.lineup(widget.lineup.key);
      if (mounted) setState(() => _list = list);
    } on TasteFitGatewayException catch (error) {
      if (mounted) setState(() => _failure = error);
    }
  }

  void _select(FitListRowView row) => widget.onSelect((
    drink: row.drink,
    verdict: row.verdict,
    noCardsNote: _list?.noCardsNote,
    judged: true,
  ));

  @override
  Widget build(BuildContext context) => LabelResultsScreen(
    title: fitLineupTitle(widget.lineup),
    rows: _list?.rows ?? const <FitListRowView>[],
    guessRows: _list?.guessRows ?? const <FitListRowView>[],
    tabbed: true,
    tabs: _list?.guessRows.isNotEmpty ?? false,
    leftOut: false,
    checking: _list == null && _failure == null ? 1 : 0,
    closeAsBack: true,
    noneTitle: fitLineupNoneTitle,
    noneNote: fitLineupNoneNote,
    failure: switch (_failure) {
      final failure? => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sheetX),
        child: AppCardError(
          key: const ValueKey<String>('fit-lineup-failed'),
          message: tasteFitJudgeFailedMessage,
          error: failure,
          onRetry: _retry,
        ),
      ),
      null => null,
    },
    onClose: () => Navigator.of(context).pop(),
    onSelect: _select,
  );
}
