import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../design/bottle_page.dart';
import '../../../widgets/app_page_scroll_view.dart';
import '../data/taste_fit_gateway.dart';
import '../../home_tour/presentation/widgets/home_tour.dart';
import '../data/taste_fit_verdict.dart';
import 'widgets/bottle_head.dart';
import 'widgets/taste_fit_fact_chips.dart';
import 'widgets/taste_fit_level_card.dart';
import 'widgets/taste_fit_paper_card.dart';
import 'taste_fit_search_screen.dart';
import '../../../widgets/app_colour_icon.dart';
import '../../../widgets/app_press_scale.dart';
import '../../../widgets/app_state_view.dart';

/// One searched bottle on one screen: its photo and names, the verdict, what
/// it is, its levels and, last, the buttons. One already drunk can be
/// recorded from here ([onRecord]).
/// A bottle tapped before its badge arrived asks [gateway] for its verdict
/// and shows a spinner in the verdict's place meanwhile; a verdict that did
/// not come says so there and can be asked for again.
class TasteFitDetailScreen extends StatefulWidget {
  const TasteFitDetailScreen({
    required this.selection,
    this.gateway,
    this.onJudged,
    this.revision = 0,
    this.saveButton,
    this.onRecord,
    super.key,
  });

  TasteFitDetailScreen.visitor(FitListRowView row, {Key? key})
    : this(
        key: key,
        selection: (
          drink: row.drink,
          verdict: row.verdict,
          noCardsNote: null,
          judged: true,
        ),
      );

  final TasteFitSelection selection;
  final TasteFitGateway? gateway;

  /// Called with the verdict this page asked for itself, once it came, and
  /// what the server says in its place while the reader has no card.
  final void Function(TasteFitVerdict? verdict, String? noCardsNote)? onJudged;

  /// Changes when a record was saved. The verdict is drawn from the
  /// reader's cards, so the page asks for it again.
  final int revision;

  /// The member's save button, at the foot; none for a guest.
  final Widget? saveButton;

  /// Starts a record of this bottle; none for a guest.
  final VoidCallback? onRecord;

  @override
  State<TasteFitDetailScreen> createState() => _TasteFitDetailScreenState();
}

class _TasteFitDetailScreenState extends State<TasteFitDetailScreen> {
  late TasteFitVerdict? _verdict = widget.selection.verdict;
  late String? _noCardsNote = widget.selection.noCardsNote;

  /// Whether the fit call has answered for this bottle. Until it has,
  /// nothing is known of the reader's cards.
  late bool _judged = widget.selection.judged;
  bool _judging = false;

  /// What judging failed with; null while it has not.
  Object? _failure;

  /// Goes up with every fit call, so a late answer to an older one is
  /// dropped.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    if (!_judged && _verdict == null) _startJudging();
  }

  @override
  void didUpdateWidget(covariant TasteFitDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision != oldWidget.revision) _startJudging();
  }

  /// Asks for the verdict. Called where a build follows.
  void _startJudging() {
    final gateway = widget.gateway;
    if (gateway == null) return;
    _judging = true;
    _failure = null;
    unawaited(_judge(gateway, ++_request));
  }

  Future<void> _judge(TasteFitGateway gateway, int request) async {
    TasteFitResponse? response;
    Object? failure;
    try {
      response = await gateway.judge(<String>[widget.selection.drink.id]);
    } on TasteFitGatewayException catch (error) {
      // Said in the verdict's place, with the retry.
      failure = error;
    }
    if (!mounted || request != _request) return;
    setState(() {
      _judging = false;
      if (response == null) {
        _failure = failure;
      } else {
        _verdict = response.verdictFor(widget.selection.drink.id);
        _noCardsNote = response.noCardsNote;
        _judged = true;
      }
    });
    if (response != null) widget.onJudged?.call(_verdict, _noCardsNote);
  }

  /// What stands under the bottle's head about the fit: the verdict card,
  /// the wait for it, why it failed, or the ask for a first card; null
  /// while nothing is known yet.
  Widget? _verdictPart(TasteFitVerdict? verdict, String? noCardsNote) {
    if (noCardsNote == null && verdict != null) {
      return TourSpot(
        step: HomeTourStep.verdict,
        child: TasteFitPaperCard(verdict: verdict),
      );
    }
    if (_judging) {
      return const AppLoadingView(
        key: ValueKey<String>('taste-fit-judging'),
        compact: true,
      );
    }
    if (_failure != null) {
      return AppCardError(
        key: const ValueKey<String>('taste-fit-judge-failed'),
        message: tasteFitJudgeFailedMessage,
        error: _failure,
        onRetry: () => setState(_startJudging),
      );
    }
    // Only a reader the server said has no cards is asked for one.
    if (_judged && noCardsNote != null) {
      return Text(
        noCardsNote,
        textAlign: TextAlign.center,
        style: AppTextStyles.modalBody,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final selection = widget.selection;
    final drink = selection.drink;
    final verdict = _verdict;
    final noCardsNote = _noCardsNote;
    final gauges = verdict?.gauges ?? const <TasteFitGauge>[];
    final saveButton = widget.saveButton;
    final onRecord = widget.onRecord;
    return AppPageScrollView(
      topPadding: AppSpacing.md,
      bottomPadding: AppSpacing.xxxl,
      child: AppContentPadding(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            BottleHead(drink: drink),
            // A verdict already shown stays while it is asked for again.
            // Its card keeps the room 결이 peeks in above its border.
            if (_verdictPart(verdict, noCardsNote)
                case final part?) ...<Widget>[
              SizedBox(
                height: noCardsNote == null && verdict != null
                    ? AppSpacing.md
                    : AppSpacing.xl,
              ),
              part,
            ],
            if (verdict != null && verdict.facts.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              TasteFitFactChips(facts: verdict.facts),
            ],
            // The bottle's levels on its kind's gauges, as the server
            // worded them.
            if (gauges.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              TasteFitLevelCard(gauges: gauges),
            ],
            if (saveButton != null || onRecord != null) ...<Widget>[
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: <Widget>[
                  if (onRecord != null) _RecordButton(onPressed: onRecord),
                  if (onRecord != null && saveButton != null)
                    const SizedBox(width: AppSpacing.sm),
                  if (saveButton != null) Expanded(child: saveButton),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 기록하기, beside the save button and quieter than it: a sand face with
/// brown words.
class _RecordButton extends StatelessWidget {
  const _RecordButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    key: const ValueKey<String>('taste-fit-record-button'),
    button: true,
    label: '이 술 기록하기',
    onTap: onPressed,
    excludeSemantics: true,
    child: AppPressScale(
      builder: (context, onPressedChanged) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        onTapDown: (_) => onPressedChanged(true),
        onTapUp: (_) => onPressedChanged(false),
        onTapCancel: () => onPressedChanged(false),
        child: Container(
          width: BottlePage.recordWidth,
          height: BottlePage.button,
          decoration: BoxDecoration(
            color: AppColors.warmSand,
            borderRadius: BorderRadius.circular(AppRadii.pill),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              const AppColourIcon(AppColourIconAsset.pencil),
              const SizedBox(width: AppSpacing.s6),
              Text(
                '기록하기',
                style: AppTextStyles.buttonLabel.copyWith(
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                  color: AppColors.actionPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
