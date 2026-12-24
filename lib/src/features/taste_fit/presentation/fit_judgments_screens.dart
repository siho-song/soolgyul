import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/catalog/drink_type.dart';
import '../../../core/format/dates.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_filter_chip.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/app_chip.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_section_action.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_tap_slop.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../recording/presentation/widgets/drink_list_card.dart';
import '../../recording/presentation/widgets/drink_result_photo.dart';
import '../../recording/presentation/widgets/drink_search_empty.dart';
import '../data/fit_judgments.dart';
import 'label_results_screen.dart';
import 'label_scan_flow.dart' show labelSearchAddedNotice;
import 'taste_fit_search_screen.dart'
    show TasteFitSelection, tasteFitJudgeFailedMessage;

const String fitJudgmentsTitle = '최근 찾아본 술';
const String fitJudgmentsMoreLabel = '더 보기';
const String fitJudgmentsDeleteLabel = '삭제';
const String fitJudgmentsCancelLabel = '취소';
const String fitJudgmentsClearLabel = '전체 삭제';
String fitJudgmentsDeletePickedLabel(int picked) =>
    picked > 0 ? '선택 삭제 ($picked)' : '선택 삭제';
const String fitJudgmentsClearTitle = '스캔한 술을 모두 삭제할까요?';
const String fitJudgmentsClearBody = '삭제한 스캔 기록은 되돌릴 수 없어요.';
const String fitJudgmentsEmpty = '카메라나 앨범 사진으로 스캔한 술이 여기에 쌓여요.';
const String fitJudgmentsKindEmpty = '선택한 종류로 스캔한 술이 없어요.';

/// The button of an empty 최근 스캔한 술 that opens the label camera.
const String fitJudgmentsScanLabel = '술병 찍기';
const String fitJudgmentsLoadFailed = '스캔한 술을 불러오지 못했어요.';

/// A judgment's first drink, and how many more: 몬테스 알파 시라 외 5병.
String fitJudgmentHeadline(FitJudgment judgment) {
  final first = judgment.drinks.first.displayName;
  final more = judgment.drinks.length - 1;
  return more > 0 ? '$first 외 $more병' : first;
}

/// 메뉴판 · 2026.11.30
String fitJudgmentMeta(FitJudgment judgment) =>
    '${judgment.source.label} · ${formatDotDate(judgment.judgedAt)}';

/// What a list opened again says when it shows no drink and only the name
/// search can be offered.
const String fitJudgmentNoneSearchNote = '이름으로 검색해 보세요.';

/// Opens [judgment]'s list again over the page: its drinks ranked by the
/// faces the member's cards give them now, as the server answers it. It
/// takes no more photos and no name search; a drink opens its fit page
/// through [onSelect]. A list that shows no drink offers a new scan
/// ([onRetake]) and the name search ([onSearch]), and the list of a member
/// without a card their first record ([onStartRecord]), each opened once
/// this page is closed.
Future<void> openFitJudgment(
  BuildContext context, {
  required FitJudgment judgment,
  required FitJudgmentLog log,
  required ValueChanged<TasteFitSelection> onSelect,
  VoidCallback? onRetake,
  VoidCallback? onSearch,
  VoidCallback? onStartRecord,
}) => Navigator.of(context).push<void>(
  // From the side, as a page on the way: the iPhone's swipe goes back.
  MaterialPageRoute<void>(
    builder: (_) => FitJudgmentResults(
      judgment: judgment,
      log: log,
      onSelect: onSelect,
      onRetake: onRetake,
      onSearch: onSearch,
      onStartRecord: onStartRecord,
    ),
  ),
);

class FitJudgmentResults extends StatefulWidget {
  const FitJudgmentResults({
    required this.judgment,
    required this.log,
    required this.onSelect,
    this.onRetake,
    this.onSearch,
    this.onStartRecord,
    super.key,
  });

  final FitJudgment judgment;
  final FitJudgmentLog log;
  final ValueChanged<TasteFitSelection> onSelect;

  /// A new scan and the name search, offered when the list shows no drink;
  /// `null` offers none.
  final VoidCallback? onRetake;
  final VoidCallback? onSearch;

  /// 기록하기 on the list of a member without a card; `null` shows no
  /// button.
  final VoidCallback? onStartRecord;

  @override
  State<FitJudgmentResults> createState() => _FitJudgmentResultsState();
}

class _FitJudgmentResultsState extends State<FitJudgmentResults> {
  FitListView? _list;

  /// What reading the list failed with: the page says so with the retry.
  FitListException? _failure;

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
      final list = await widget.log.list(widget.judgment.id);
      if (mounted) setState(() => _list = list);
    } on FitListException catch (error) {
      if (mounted) setState(() => _failure = error);
    }
  }

  /// Adds [bottle], told as the bottle of [name] (a name several go by),
  /// to the list, and says so; told to be the bottle already listed for
  /// the name, only the name leaves and nothing is said.
  Future<void> _choose(FitListNameView name, FitListRowView bottle) async {
    final listed = bottle.drink.id == name.picked;
    final FitListView list;
    try {
      list = await widget.log.addDrink(
        widget.judgment.id,
        widget.judgment.source,
        bottle.drink.id,
        name: name.name,
      );
    } on FitListException {
      if (mounted) showAppSnackBar(context, tasteFitJudgeFailedMessage);
      return;
    }
    if (!mounted) return;
    setState(() => _list = list.newer(_list));
    if (!listed) {
      showAppSnackBar(
        context,
        labelSearchAddedNotice(bottle.drink.displayName),
      );
    }
  }

  void _select(FitListRowView row) => widget.onSelect((
    drink: row.drink,
    verdict: row.verdict,
    noCardsNote: _list?.noCardsNote,
    judged: true,
  ));

  /// Closes this page, then does [then].
  VoidCallback? _closeThen(VoidCallback? then) => switch (then) {
    final then? => () {
      Navigator.of(context).pop();
      then();
    },
    null => null,
  };

  @override
  Widget build(BuildContext context) => LabelResultsScreen(
    rows: _list?.rows ?? const <FitListRowView>[],
    guessRows: _list?.guessRows ?? const <FitListRowView>[],
    unjudgedRows: _list?.unjudgedRows ?? const <FitListRowView>[],
    names: _list?.names ?? const <FitListNameView>[],
    onChoose: (name, bottle) => unawaited(_choose(name, bottle)),
    tabbed: true,
    noCardsNote: _list?.noCardsNote,
    onStartRecord: _closeThen(widget.onStartRecord),
    leftOut: _list?.leftOut ?? false,
    checking: _list == null && _failure == null ? 1 : 0,
    closeAsBack: true,
    onMore: _closeThen(widget.onRetake),
    onSearch: _closeThen(widget.onSearch),
    // The note names only what the page offers.
    noneNote: widget.onRetake == null
        ? fitJudgmentNoneSearchNote
        : labelResultsNoneNote,
    failure: switch (_failure) {
      final failure? => Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sheetX),
        child: AppCardError(
          key: const ValueKey<String>('fit-judgment-results-failed'),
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

/// One judgment on a list: its first drink's photo, the drink and how many
/// more, and where and when it was judged; [trailing] at the right end.
class FitJudgmentRow extends StatelessWidget {
  const FitJudgmentRow({
    required this.judgment,
    required this.onTap,
    required Widget this.trailing,
    super.key,
  }) : _onCard = false;

  /// The row of the whole list, on its white card and without a chevron.
  const FitJudgmentRow.onCard({
    required this.judgment,
    required this.onTap,
    this.trailing,
    super.key,
  }) : _onCard = true;

  final FitJudgment judgment;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool _onCard;

  @override
  Widget build(BuildContext context) => _onCard ? _cardRow() : _row();

  Widget _cardRow() {
    final drink = judgment.drinks.first;
    return DrinkListRow(
      key: ValueKey<String>('fit-judgment-${judgment.id}'),
      name: fitJudgmentHeadline(judgment),
      facts: fitJudgmentMeta(judgment),
      photoUrl: drink.photoUrl,
      kind: DrinkType.fromKey(drink.categoryKey) ?? drink.category.type,
      onTap: onTap,
      trailing: trailing,
    );
  }

  Widget _row() => Material(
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
            ?trailing,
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
/// With none kept at all it offers the label camera ([onScan]).
class FitJudgmentsScreen extends StatefulWidget {
  const FitJudgmentsScreen({
    required this.log,
    required this.editing,
    required this.onOpen,
    this.onScan,
    super.key,
  });

  final FitJudgmentLog log;
  final FitJudgmentsEditing editing;
  final ValueChanged<FitJudgment> onOpen;

  /// Opens the label camera; `null` where there is none (the web).
  final VoidCallback? onScan;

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

  /// Shows [judgments], the list of the chosen kind; [anyKept] is whether
  /// the account keeps any judgment at all, of whatever kind. A checked
  /// judgment of another kind stays checked while a kind is chosen; one
  /// gone from the whole list is let go.
  void _show(List<FitJudgment> judgments, {required bool anyKept}) {
    _judgments = judgments;
    if (_source == null) {
      _picked.retainAll(<String>{for (final one in judgments) one.id});
    }
    widget.editing.hasJudgments = anyKept;
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() => _loadError = null);
    try {
      final gateway = widget.log.gateway;
      final page = await gateway.judgments(
        source: _source,
        limit: FitJudgmentsScreen.pageSize,
      );
      // A kind with none may stand beside others that have some.
      final anyKept =
          page.judgments.isNotEmpty ||
          (_source != null &&
              (await gateway.judgments(limit: 1)).judgments.isNotEmpty);
      if (!mounted || request != _request) return;
      setState(() => _show(page.judgments, anyKept: anyKept));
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
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Row(
              children: <Widget>[
                for (final (source, label) in <(FitJudgmentSource?, String)>[
                  (null, '전체'),
                  for (final source in FitJudgmentSource.known)
                    (source, source.label),
                ]) ...<Widget>[
                  AppFilterChip(
                    key: ValueKey<String>(
                      'fit-judgments-filter-${source?.wire ?? 'all'}',
                    ),
                    label: label,
                    selected: _source == source,
                    filled: true,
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
      return Center(
        child: DrinkSearchEmpty(
          message: _source == null ? fitJudgmentsEmpty : fitJudgmentsKindEmpty,
          action: switch (widget.onScan) {
            final scan? when _source == null => AppSectionAction(
              key: const ValueKey<String>('fit-judgments-scan'),
              label: fitJudgmentsScanLabel,
              large: true,
              onPressed: scan,
            ),
            _ => null,
          },
        ),
      );
    }
    return ListView(
      key: const ValueKey<String>('fit-judgments-list'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xxs,
        AppSpacing.lg,
        AppSpacing.xxxl,
      ),
      children: <Widget>[
        DrinkListCard(
          children: <Widget>[
            for (final judgment in judgments)
              FitJudgmentRow.onCard(
                judgment: judgment,
                onTap: selecting
                    ? () => _toggle(judgment)
                    : () => widget.onOpen(judgment),
                trailing: selecting
                    ? _PickMark(picked: _picked.contains(judgment.id))
                    : null,
              ),
          ],
        ),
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
