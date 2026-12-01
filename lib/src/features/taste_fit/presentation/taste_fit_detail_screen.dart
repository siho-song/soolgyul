import '../../../widgets/drink_photo_placeholder.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/sensory/sensory_gauges.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_page_scroll_view.dart';
import '../../onboarding/data/sensory_questionnaire_data.dart';
import '../data/taste_fit_gateway.dart';
import '../../catalog/data/catalog_drink.dart';
import '../data/taste_fit_verdict.dart';
import 'widgets/taste_fit_headline.dart';
import 'widgets/taste_fit_fact_chips.dart';
import 'widgets/taste_fit_level_card.dart';
import 'widgets/taste_fit_paper_card.dart';
import 'taste_fit_search_screen.dart';
import '../../../widgets/app_network_image.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_surface.dart';

/// One searched bottle: photo and names, and the verdict and the levels on
/// two 한지 notes. It is looked at before buying, so no record starts here.
/// A bottle tapped before its badge arrived asks [gateway] for its verdict
/// and shows a spinner in the verdict's place meanwhile; a verdict that did
/// not come says so there and can be asked for again.
class TasteFitDetailScreen extends StatefulWidget {
  const TasteFitDetailScreen({
    required this.selection,
    this.gateway,
    this.onJudged,
    this.revision = 0,
    this.gaugeSheet = bundledGaugeDefinitions,
    super.key,
  });

  /// Reads the gauge sheet the levels are named and drawn by.
  final Future<SensoryGaugeDefinitions> Function() gaugeSheet;

  final TasteFitSelection selection;
  final TasteFitGateway? gateway;

  /// Called with the verdict this page asked for itself, once it came, and
  /// what the server says in its place while the reader has no card.
  final void Function(TasteFitVerdict? verdict, String? noCardsNote)? onJudged;

  /// Changes when a record was saved. The verdict is drawn from the
  /// reader's cards, so the page asks for it again.
  final int revision;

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

  /// The gauge sheet, read once for the page.
  late final Future<SensoryGaugeDefinitions> _sheet = widget.gaugeSheet();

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

  /// What stands under the bottle's name about the fit: the verdict, the
  /// wait for it, why it failed, or the ask for a first card; null while
  /// nothing is known yet.
  Widget? _verdictPart(TasteFitVerdict? verdict, String? noCardsNote) {
    if (noCardsNote == null && verdict != null) {
      return TasteFitPaperCard(verdict: verdict);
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
    final facts = <String>[
      ?drink.category.type?.label,
      ?drink.styleLabel,
    ].join(' · ');
    final levels = verdict?.levels ?? const <String, int>{};
    return AppPageScrollView(
      topPadding: AppSpacing.md,
      bottomPadding: AppSpacing.xxxl,
      child: AppContentPadding(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(child: _Photo(url: drink.photoUrl)),
            const SizedBox(height: AppSpacing.s14),
            Text(
              drink.displayName,
              textAlign: TextAlign.center,
              style: AppTextStyles.sectionTitle,
            ),
            if (noCardsNote == null && verdict != null) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              TasteFitHeadline(verdict: verdict),
            ],
            if (drink.nameEn case final nameEn?) ...<Widget>[
              const SizedBox(height: AppSpacing.s6),
              Text(
                nameEn,
                textAlign: TextAlign.center,
                style: AppTextStyles.body,
              ),
            ],
            if (facts.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              Text(
                facts,
                textAlign: TextAlign.center,
                style: AppTextStyles.body,
              ),
            ],
            if (drink.abvLabel case final abv?) ...<Widget>[
              const SizedBox(height: AppSpacing.s6),
              _AbvStatement(abvLabel: abv),
            ],
            if (verdict != null && verdict.facts.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              TasteFitFactChips(facts: verdict.facts),
            ],
            // A verdict already shown stays while it is asked for again.
            if (_verdictPart(verdict, noCardsNote)
                case final part?) ...<Widget>[const AppSectionRule(), part],
            // The levels wait for the sheet that names them.
            if (levels.isNotEmpty)
              FutureBuilder<SensoryGaugeDefinitions>(
                future: _sheet,
                builder: (context, sheet) {
                  final data = sheet.data;
                  if (data == null) return const SizedBox.shrink();
                  final card = TasteFitLevelCard(
                    levels: levels,
                    sheet: data,
                    categoryKey: drink.categoryKey ?? drink.category.type?.key,
                    styleKey: drink.styleKey,
                  );
                  if (card.rows.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[const AppSectionRule(), card],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// The strength the way a label prints it: "ALC. 40% VOL", small and spaced.
class _AbvStatement extends StatelessWidget {
  const _AbvStatement({required this.abvLabel});

  final String abvLabel;

  @override
  Widget build(BuildContext context) {
    return Text(
      'ALC. $abvLabel VOL',
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontFamily: AppFonts.body,
        fontSize: 12,
        height: 1.2,
        fontWeight: FontWeight.w500,
        letterSpacing: 1.4,
        color: AppColors.textSecondary,
      ),
    );
  }
}

/// The bottle in a 150×200 frame; without a photo the placeholder drawing keeps
/// the frame so the names sit at the same height.
class _Photo extends StatelessWidget {
  const _Photo({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    const placeholder = DrinkPhotoPlaceholder();
    return Container(
      width: 150,
      height: 200,
      padding: const EdgeInsets.all(AppSpacing.xxs),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: url == null
          ? placeholder
          : Image(
              image: networkImageProvider(url!),
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
  }
}
