import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/format/dates.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_filter_chip.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_icon_button.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_tap_slop.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../recording/presentation/widgets/drink_result_photo.dart';
import '../data/fit_judgments.dart';
import '../data/taste_fit_gateway.dart';
import '../data/taste_fit_verdict.dart';
import 'label_results_screen.dart';
import 'taste_fit_search_screen.dart' show TasteFitSelection;

const String fitJudgmentsTitle = '최근 판정한 술';
const String fitJudgmentsMoreLabel = '더보기';
const String fitJudgmentsClearLabel = '전체 지우기';
const String fitJudgmentsEmpty = '카메라나 앨범 사진으로 판정한 술이 여기에 쌓여요.';

/// What a judgment found, under the title of its list.
String fitJudgmentFoundNote(FitJudgmentSource source, int found) =>
    switch (source) {
      FitJudgmentSource.bottle => '찍은 사진에서 $found병을 찾았어요.',
      FitJudgmentSource.menu => '메뉴판에서 $found개를 찾았어요.',
      FitJudgmentSource.album => '사진에서 $found개를 찾았어요.',
    };

/// A judgment's first drink, and how many more: 몬테스 알파 시라 외 5병.
String fitJudgmentHeadline(FitJudgment judgment) {
  final first = judgment.drinks.first.displayName;
  final more = judgment.drinks.length - 1;
  return more > 0 ? '$first 외 $more병' : first;
}

/// 메뉴판 · 2026.11.30
String fitJudgmentMeta(FitJudgment judgment) =>
    '${judgment.source.label} · ${formatDotDate(judgment.judgedAt)}';

/// Opens [judgment]'s list again over the page: its drinks ranked by the
/// faces the member's cards give them now. It takes no more photos and no
/// name search; a drink opens its fit page through [onSelect].
Future<void> openFitJudgment(
  BuildContext context, {
  required FitJudgment judgment,
  required ValueChanged<TasteFitSelection> onSelect,
  TasteFitGateway? tasteFitGateway,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => FitJudgmentResults(
      judgment: judgment,
      onSelect: onSelect,
      tasteFitGateway: tasteFitGateway,
    ),
  ),
);

class FitJudgmentResults extends StatefulWidget {
  const FitJudgmentResults({
    required this.judgment,
    required this.onSelect,
    this.tasteFitGateway,
    super.key,
  });

  final FitJudgment judgment;
  final ValueChanged<TasteFitSelection> onSelect;
  final TasteFitGateway? tasteFitGateway;

  @override
  State<FitJudgmentResults> createState() => _FitJudgmentResultsState();
}

class _FitJudgmentResultsState extends State<FitJudgmentResults> {
  TasteFitResponse? _fit;

  @override
  void initState() {
    super.initState();
    unawaited(_judge());
  }

  /// The faces as the cards stand now; without them the drinks are listed
  /// in the order found.
  Future<void> _judge() async {
    final gateway = widget.tasteFitGateway;
    if (gateway == null) return;
    try {
      final fit = await gateway.judge(<String>[
        for (final drink in widget.judgment.drinks) drink.id,
      ]);
      if (mounted) setState(() => _fit = fit);
    } on TasteFitGatewayException {
      // The drinks stay listed without faces.
    }
  }

  void _select(CatalogDrink drink) {
    final fit = _fit;
    widget.onSelect((
      drink: drink,
      verdict: fit?.verdictFor(drink.id),
      hasCards: fit?.hasCards ?? true,
      judged: fit != null,
    ));
  }

  @override
  Widget build(BuildContext context) => LabelResultsScreen(
    finds: widget.judgment.drinks,
    fit: _fit,
    foundNote: (found) => fitJudgmentFoundNote(widget.judgment.source, found),
    onClose: () => Navigator.of(context).pop(),
    onSelect: _select,
  );
}

/// One judgment on a list: its first drink's photo, the drink and how many
/// more, and where and when it was judged; [trailing] at the right end.
class FitJudgmentRow extends StatelessWidget {
  const FitJudgmentRow({
    required this.judgment,
    required this.onTap,
    required this.trailing,
    super.key,
  });

  final FitJudgment judgment;
  final VoidCallback onTap;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      key: ValueKey<String>('fit-judgment-${judgment.id}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          children: <Widget>[
            DrinkResultPhoto(
              url: judgment.drinks.first.photoUrl,
              selected: false,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    fitJudgmentHeadline(judgment),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.menuItemTitle,
                  ),
                  Text(
                    fitJudgmentMeta(judgment),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption,
                  ),
                ],
              ),
            ),
            trailing,
          ],
        ),
      ),
    ),
  );
}

const _chevron = AppIcon(
  AppIconAsset.next,
  size: AppSizes.iconMd,
  color: AppColors.textSecondary,
);

/// The chevron at a row's right end.
Widget get fitJudgmentChevron => _chevron;

/// 최근 판정한 술 in full: the chips over the list keep one source; each row
/// opens its list again, and its trash takes it out. 전체 지우기 empties it.
class FitJudgmentsScreen extends StatefulWidget {
  const FitJudgmentsScreen({
    required this.log,
    required this.onOpen,
    super.key,
  });

  final FitJudgmentLog log;
  final ValueChanged<FitJudgment> onOpen;

  /// The judgments kept on the account; one page holds them all.
  static const int pageSize = 50;

  @override
  State<FitJudgmentsScreen> createState() => _FitJudgmentsScreenState();
}

class _FitJudgmentsScreenState extends State<FitJudgmentsScreen> {
  FitJudgmentSource? _source;
  List<FitJudgment>? _judgments;
  Object? _loadError;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    widget.log.changes.addListener(_reload);
    unawaited(_load());
  }

  @override
  void dispose() {
    widget.log.changes.removeListener(_reload);
    super.dispose();
  }

  void _reload() => unawaited(_load());

  Future<void> _load() async {
    final request = ++_request;
    setState(() => _loadError = null);
    try {
      final page = await widget.log.gateway.judgments(
        source: _source,
        limit: FitJudgmentsScreen.pageSize,
      );
      if (!mounted || request != _request) return;
      setState(() => _judgments = page.judgments);
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _judgments = null;
        _loadError = error;
      });
    }
  }

  void _choose(FitJudgmentSource? source) {
    setState(() {
      _source = _source == source ? null : source;
      _judgments = null;
    });
    unawaited(_load());
  }

  /// Takes [judgment] out at once; a failure brings it back and says so.
  Future<void> _delete(FitJudgment judgment) async {
    final shown = _judgments;
    setState(() {
      _judgments = <FitJudgment>[
        for (final one in shown ?? const <FitJudgment>[])
          if (one.id != judgment.id) one,
      ];
    });
    try {
      await widget.log.delete(judgment.id);
    } catch (error) {
      if (!mounted) return;
      setState(() => _judgments = shown);
      showAppSnackBar(
        context,
        failureLine(error, '지우지 못했어요. 잠시 후 다시 시도해 주세요.'),
      );
    }
  }

  Future<void> _clear() async {
    final shown = _judgments;
    setState(() => _judgments = const <FitJudgment>[]);
    try {
      await widget.log.clear();
    } catch (error) {
      if (!mounted) return;
      setState(() => _judgments = shown);
      showAppSnackBar(
        context,
        failureLine(error, '지우지 못했어요. 잠시 후 다시 시도해 주세요.'),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      const SizedBox(height: AppSpacing.sm),
      AppTapSlop(
        slop: AppFilterChip.rowTapSlop,
        along: Axis.horizontal,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenX),
          child: Row(
            children: <Widget>[
              for (final (source, label) in <(FitJudgmentSource?, String)>[
                (null, '전체'),
                for (final source in FitJudgmentSource.values)
                  (source, source.label),
              ]) ...<Widget>[
                AppFilterChip(
                  key: ValueKey<String>(
                    'fit-judgments-filter-${source?.wire ?? 'all'}',
                  ),
                  label: label,
                  selected: _source == source,
                  onPressed: () => _choose(source),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      Expanded(child: _list()),
    ],
  );

  Widget _list() {
    if (_loadError case final error?) {
      return Center(
        child: AppErrorView(
          title: '판정한 술을 불러오지 못했어요',
          error: error,
          onRetry: () => unawaited(_load()),
        ),
      );
    }
    final judgments = _judgments;
    if (judgments == null) return const AppLoadingView();
    if (judgments.isEmpty) {
      return const Center(
        child: AppEmptyView(
          icon: AppIconAsset.camera,
          message: fitJudgmentsEmpty,
        ),
      );
    }
    return ListView(
      key: const ValueKey<String>('fit-judgments-list'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenX,
        0,
        AppSpacing.screenX,
        AppSpacing.xxxl,
      ),
      children: <Widget>[
        // 전체 지우기 clears every source, so it stands over 전체 only.
        if (_source == null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: const ValueKey<String>('fit-judgments-clear'),
              onPressed: () => unawaited(_clear()),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textTertiary,
                minimumSize: const Size(0, 36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                fitJudgmentsClearLabel,
                style: AppTextStyles.caption,
              ),
            ),
          ),
        for (final (index, judgment) in judgments.indexed) ...<Widget>[
          if (index > 0)
            const Divider(height: 1, color: AppColors.borderSubtle),
          FitJudgmentRow(
            judgment: judgment,
            onTap: () => widget.onOpen(judgment),
            trailing: AppIconButton(
              key: ValueKey<String>('fit-judgment-delete-${judgment.id}'),
              tooltip: '지우기',
              onPressed: () => unawaited(_delete(judgment)),
              child: const AppIcon(
                AppIconAsset.trash,
                size: AppSizes.iconMd,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
