import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../widgets/app_chip.dart';
import '../../../widgets/app_state_view.dart';
import '../data/taste_fit_gateway.dart';
import 'label_results_screen.dart';
import 'taste_fit_search_screen.dart'
    show TasteFitSelection, tasteFitJudgeFailedMessage;

/// 위스키 · 가격대별 인기 술: what a lineup's page is called.
String fitLineupTitle(LineupCard lineup) =>
    '${lineup.kind.label} · ${lineup.note}';

/// The band that takes every band of the list (상관없어요).
const String fitLineupAnyBand = 'any';

/// A lineup with no bottle to show, which the home lists no card for.
const String fitLineupNoneTitle = '아직 준비 중인 리스트예요';
const String fitLineupNoneNote = '금방 채워 넣을게요.';

/// Opens the 인기 술 list [lineup] over the page, its bottles as the server
/// judged them for the member. Its price bands sit under the title as
/// chips, [band] picked first (상관없어요, every band, without one); another
/// chip asks that band's bottles alone. With a guess among them the page has the 확인 and
/// 추측 tabs of a scan's list; with none it is one ranked list and no tabs.
/// There is no 미확인: every bottle is judged or guessed. A bottle opens its
/// fit page through [onSelect].
Future<void> openFitLineup(
  BuildContext context, {
  required LineupCard lineup,
  required TasteFitGateway gateway,
  required ValueChanged<TasteFitSelection> onSelect,
  String? band,
}) => Navigator.of(context).push<void>(
  // From the side, as a page on the way: the iPhone's swipe goes back.
  MaterialPageRoute<void>(
    builder: (_) => FitLineupResults(
      lineup: lineup,
      band: band,
      gateway: gateway,
      onSelect: onSelect,
    ),
  ),
);

class FitLineupResults extends StatefulWidget {
  const FitLineupResults({
    required this.lineup,
    required this.gateway,
    required this.onSelect,
    this.band,
    super.key,
  });

  final LineupCard lineup;

  /// The band the page opens on; null for every band.
  final String? band;
  final TasteFitGateway gateway;
  final ValueChanged<TasteFitSelection> onSelect;

  @override
  State<FitLineupResults> createState() => _FitLineupResultsState();
}

class _FitLineupResultsState extends State<FitLineupResults> {
  LineupFitView? _list;

  /// The bands the list gave, kept while another band's bottles load.
  List<PriceBand> _bands = const <PriceBand>[];

  /// The band asked for; null for every band.
  late String? _band = widget.band;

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
    final band = _band;
    try {
      final list = await widget.gateway.lineup(widget.lineup.key, band: band);
      if (!mounted || band != _band) return;
      setState(() {
        _list = list;
        if (list.bands.isNotEmpty) _bands = list.bands;
      });
    } on TasteFitGatewayException catch (error) {
      if (mounted && band == _band) setState(() => _failure = error);
    }
  }

  void _pick(String band) {
    if (band == (_list?.band ?? _band)) return;
    setState(() {
      _band = band;
      _list = null;
      _failure = null;
    });
    unawaited(_load());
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
    header: _bands.isEmpty
        ? null
        : _BandChips(
            bands: _bands,
            picked: _list?.band ?? _band ?? fitLineupAnyBand,
            onPick: _pick,
          ),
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

/// The lineup's price bands in one scrolling row, the shown one picked.
/// 상관없어요, which the page opens on, comes first so it is in sight; the
/// bands follow cheapest first.
class _BandChips extends StatelessWidget {
  const _BandChips({
    required this.bands,
    required this.picked,
    required this.onPick,
  });

  final List<PriceBand> bands;
  final String picked;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: const ValueKey<String>('fit-lineup-bands'),
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.sheetX,
      AppSpacing.sm,
      AppSpacing.sheetX,
      0,
    ),
    child: Row(
      children: <Widget>[
        for (final (index, band) in <PriceBand>[
          ...bands.where((band) => band.key == fitLineupAnyBand),
          ...bands.where((band) => band.key != fitLineupAnyBand),
        ].indexed) ...<Widget>[
          if (index > 0) const SizedBox(width: AppSpacing.sm),
          AppChip(
            key: ValueKey<String>('fit-lineup-band:${band.key}'),
            label: band.label,
            size: AppChipSize.filter,
            variant: AppChipVariant.outline,
            selected: band.key == picked,
            onPressed: () => onPick(band.key),
          ),
        ],
      ],
    ),
  );
}
