import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/format/dates.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_filter_chip.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/app_chip.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_icon.dart';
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

const String fitJudgmentsTitle = '최근 스캔한 술';
const String fitJudgmentsMoreLabel = '더보기';
const String fitJudgmentsDeleteLabel = '삭제';
const String fitJudgmentsCancelLabel = '취소';
const String fitJudgmentsClearLabel = '전체 삭제';
String fitJudgmentsDeletePickedLabel(int picked) =>
    picked > 0 ? '선택 삭제 ($picked)' : '선택 삭제';
const String fitJudgmentsClearTitle = '스캔한 술을 모두 삭제할까요?';
const String fitJudgmentsClearBody = '삭제한 기록은 되돌릴 수 없어요.';
const String fitJudgmentsEmpty = '카메라나 앨범 사진으로 스캔한 술이 여기에 쌓여요.';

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
    closeAsBack: true,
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

/// What the header's 삭제 chip and the 더보기 list share: whether rows are
/// being picked to delete, and whether there is any row to pick.
class FitJudgmentsEditing extends ChangeNotifier {
  bool _selecting = false;
  bool _hasJudgments = false;

  bool get selecting => _selecting;
  bool get hasJudgments => _hasJudgments;

  void toggle() => _set(selecting: !_selecting);
  void stop() => _set(selecting: false);

  set hasJudgments(bool value) {
    if (value == _hasJudgments) return;
    _hasJudgments = value;
    // With nothing left there is nothing to pick.
    if (!value) _selecting = false;
    notifyListeners();
  }

  void _set({required bool selecting}) {
    if (selecting == _selecting) return;
    _selecting = selecting;
    notifyListeners();
  }
}

/// The chip at the header's right: 삭제 starts picking, 취소 ends it. Not
/// there while the list is empty.
class FitJudgmentsDeleteChip extends StatelessWidget {
  const FitJudgmentsDeleteChip({required this.editing, super.key});

  final FitJudgmentsEditing editing;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: editing,
    builder: (context, _) {
      if (!editing.hasJudgments) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(right: AppSpacing.md),
        child: Center(
          child: AppChip(
            key: const ValueKey<String>('fit-judgments-delete-chip'),
            label: editing.selecting
                ? fitJudgmentsCancelLabel
                : fitJudgmentsDeleteLabel,
            onPressed: editing.toggle,
          ),
        ),
      );
    },
  );
}

/// 최근 스캔한 술 in full: the chips over the list keep one source; a row
/// opens its list again. While [editing] picks, a row is checked instead,
/// and the bar at the bottom takes out the checked ones or all of them.
class FitJudgmentsScreen extends StatefulWidget {
  const FitJudgmentsScreen({
    required this.log,
    required this.editing,
    required this.onOpen,
    super.key,
  });

  final FitJudgmentLog log;
  final FitJudgmentsEditing editing;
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
  final Set<String> _picked = <String>{};
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    widget.log.changes.addListener(_reload);
    widget.editing.addListener(_editingChanged);
    unawaited(_load());
  }

  @override
  void dispose() {
    widget.log.changes.removeListener(_reload);
    widget.editing.removeListener(_editingChanged);
    super.dispose();
  }

  void _reload() => unawaited(_load());

  /// Picking ended: nothing stays checked.
  void _editingChanged() {
    if (!widget.editing.selecting && _picked.isNotEmpty) {
      setState(_picked.clear);
    } else {
      setState(() {});
    }
  }

  void _show(List<FitJudgment>? judgments) {
    _judgments = judgments;
    if (judgments != null) {
      _picked.retainAll(<String>{for (final one in judgments) one.id});
      widget.editing.hasJudgments = judgments.isNotEmpty;
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() => _loadError = null);
    try {
      final page = await widget.log.gateway.judgments(
        source: _source,
        limit: FitJudgmentsScreen.pageSize,
      );
      if (!mounted || request != _request) return;
      setState(() => _show(page.judgments));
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

  void _toggle(FitJudgment judgment) => setState(() {
    if (!_picked.remove(judgment.id)) _picked.add(judgment.id);
  });

  /// Takes out the checked ones; a failure leaves them and says so.
  Future<void> _deletePicked() async {
    if (_picked.isEmpty || _deleting) return;
    setState(() => _deleting = true);
    try {
      await widget.log.delete(_picked.toList());
      if (!mounted) return;
      widget.editing.stop();
    } catch (error) {
      if (mounted) {
        showAppSnackBar(
          context,
          failureLine(error, '삭제하지 못했어요. 잠시 후 다시 시도해 주세요.'),
        );
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  /// Asks first, then takes out every judgment, of every source.
  Future<void> _clear() async {
    if (_deleting) return;
    final clear = await showAppDialog<bool>(
      context: context,
      builder: (context) => AppDialogBody(
        title: fitJudgmentsClearTitle,
        body: fitJudgmentsClearBody,
        actions: <Widget>[
          AppButton(
            label: fitJudgmentsCancelLabel,
            onPressed: () => Navigator.of(context).pop(false),
            variant: AppButtonVariant.neutral,
            size: AppButtonSize.popup,
          ),
          AppButton(
            key: const ValueKey<String>('fit-judgments-clear-confirm'),
            label: fitJudgmentsClearLabel,
            onPressed: () => Navigator.of(context).pop(true),
            variant: AppButtonVariant.destructive,
            size: AppButtonSize.popup,
          ),
        ],
      ),
    );
    if (!(clear ?? false) || !mounted) return;
    setState(() => _deleting = true);
    try {
      await widget.log.clear();
      if (mounted) widget.editing.stop();
    } catch (error) {
      if (mounted) {
        showAppSnackBar(
          context,
          failureLine(error, '삭제하지 못했어요. 잠시 후 다시 시도해 주세요.'),
        );
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selecting = widget.editing.selecting;
    return Column(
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
        Expanded(child: _list(selecting)),
        if (selecting) _deleteBar(),
      ],
    );
  }

  Widget _deleteBar() => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenX,
        AppSpacing.sm,
        AppSpacing.screenX,
        AppSpacing.lg,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: AppButton(
              key: const ValueKey<String>('fit-judgments-clear'),
              label: fitJudgmentsClearLabel,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.sheet,
              onPressed: _deleting ? null : () => unawaited(_clear()),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: AppButton(
              key: const ValueKey<String>('fit-judgments-delete-picked'),
              label: fitJudgmentsDeletePickedLabel(_picked.length),
              // Flat, like its neighbour: the bar lies on the page.
              size: AppButtonSize.sheet,
              onPressed: _picked.isEmpty || _deleting
                  ? null
                  : () => unawaited(_deletePicked()),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _list(bool selecting) {
    if (_loadError case final error?) {
      return Center(
        child: AppErrorView(
          title: '스캔한 술을 불러오지 못했어요',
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
        for (final (index, judgment) in judgments.indexed) ...<Widget>[
          if (index > 0)
            const Divider(height: 1, color: AppColors.borderSubtle),
          FitJudgmentRow(
            judgment: judgment,
            onTap: selecting
                ? () => _toggle(judgment)
                : () => widget.onOpen(judgment),
            trailing: selecting
                ? _PickMark(picked: _picked.contains(judgment.id))
                : fitJudgmentChevron,
          ),
        ],
      ],
    );
  }
}

/// A row's check while judgments are picked: an empty ring, or filled with
/// a check once picked.
class _PickMark extends StatelessWidget {
  const _PickMark({required this.picked});

  final bool picked;

  @override
  Widget build(BuildContext context) => Semantics(
    checked: picked,
    child: Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: picked ? AppColors.actionPrimary : Colors.transparent,
        border: Border.all(
          color: picked ? AppColors.actionPrimary : AppColors.borderStrong,
          width: 1.5,
        ),
      ),
      child: picked
          ? const AppIcon(
              AppIconAsset.checkMark,
              size: 16,
              color: AppColors.textOnPrimary,
            )
          : null,
    ),
  );
}
