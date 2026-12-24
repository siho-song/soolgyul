import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/catalog/drink_type.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_filter_chip.dart';
import '../../../widgets/app_colour_icon.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_icon_button.dart';
import '../../../widgets/app_page_scroll_view.dart';
import '../../../widgets/app_section_action.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_tap_slop.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../recording/presentation/widgets/drink_search_results.dart'
    show isNearScrollEnd;
import '../../taste_fit/data/saved_drinks_gateway.dart';
import '../../taste_fit/data/taste_fit_gateway.dart';
import '../../taste_fit/presentation/widgets/taste_fit_badge.dart';
import 'widgets/bottle_tile.dart';

/// 내 술 저장고: the bottles the reader saved from the fit page, newest first,
/// on one white card. The chips over the list ask the server for
/// the bottles of one 주종. Each row carries the face the server gives the
/// bottle from the reader's cards as they stand now, not the one it had
/// when it was saved. A row opens the bottle's fit page; its bookmark takes it
/// out of the list, to be put back from the notice, as a term leaves 나의
/// 용어 사전.
class SavedDrinksScreen extends StatefulWidget {
  const SavedDrinksScreen({
    required this.onOpen,
    this.gateway,
    this.savedDrinks,
    this.onFindDrinks,
    this.revision = 0,
    this.recordsRevision = 0,
    super.key,
  });

  /// The saved drinks with their faces; `null` shows an empty list
  /// (previews and tests).
  final TasteFitGateway? gateway;
  final ValueChanged<CatalogDrink> onOpen;

  /// Takes a bottle out from its row's bookmark and puts it back; `null`
  /// shows no bookmark.
  final SavedDrinksGateway? savedDrinks;

  /// Opens 내게 맞는 술 찾기 from the empty list; `null` shows no way there.
  final VoidCallback? onFindDrinks;

  /// Changes when a bottle was saved or taken out on its fit page, so the
  /// list loads again.
  final int revision;

  /// Changes when a record was saved. The faces are drawn from the reader's
  /// cards, so the rows on screen ask for theirs again.
  final int recordsRevision;

  @override
  State<SavedDrinksScreen> createState() => _SavedDrinksScreenState();
}

class _SavedDrinksScreenState extends State<SavedDrinksScreen> {
  /// The rows of the 주종 chosen, newest first, each with its face.
  List<FitListRowView>? _rows;
  int _total = 0;
  bool _hasCards = true;

  /// The 주종 whose bottles are listed; `null` lists them all.
  DrinkType? _type;

  /// What the load failed with; null while it has not.
  Object? _loadError;
  bool _loadingMore = false;

  /// What the last next page failed with; null while it has not.
  Object? _moreError;

  /// The bottles whose bookmark the server has not answered yet.
  final Set<String> _removing = <String>{};

  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SavedDrinksScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A bottle saved or taken out, or a record that changes the faces.
    if (widget.gateway != oldWidget.gateway ||
        widget.revision != oldWidget.revision ||
        widget.recordsRevision != oldWidget.recordsRevision) {
      _load();
    }
  }

  /// The first page, read again. [pulled] when the reader pulled the list
  /// down: the rows on screen then stay if it cannot be read, with a
  /// notice saying so.
  Future<void> _load({bool pulled = false}) async {
    final gateway = widget.gateway;
    final request = ++_request;
    if (gateway == null) {
      setState(() => _rows = const <FitListRowView>[]);
      return;
    }
    setState(() {
      _loadError = null;
      _moreError = null;
      _loadingMore = false;
    });
    try {
      final page = await gateway.saved(kind: _type?.key);
      if (!mounted || request != _request) return;
      setState(() {
        _rows = page.rows;
        _total = page.total;
        _hasCards = page.hasCards;
      });
    } catch (error) {
      if (!mounted || request != _request) return;
      if (pulled && _rows != null) {
        showAppSnackBar(
          context,
          failureLine(error, '내 술 저장고를 새로 불러오지 못했어요. 잠시 후 다시 시도해 주세요.'),
        );
        return;
      }
      setState(() {
        _rows = null;
        _loadError = error;
      });
    }
  }

  /// The row's bookmark: takes the bottle out at once, and offers to put it
  /// back. The notice outlives the screen, so the putting back works
  /// through the gateway and messenger it was handed.
  Future<void> _remove(CatalogDrink drink) async {
    final gateway = widget.savedDrinks;
    if (gateway == null) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _removing.add(drink.id));
    try {
      await gateway.unsave(drink.id);
      if (mounted) {
        setState(() {
          _rows = <FitListRowView>[
            for (final shown in _rows ?? const <FitListRowView>[])
              if (shown.drink.id != drink.id) shown,
          ];
          _total = _total > 0 ? _total - 1 : 0;
        });
      }
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          appSnackBar(
            '내 술 저장고에서 뺐어요.',
            actionLabel: '실행 취소',
            onAction: () => _restore(drink, gateway, messenger),
          ),
        );
    } catch (error) {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(appSnackBar(failureLine(error, '빼지 못했어요. 다시 시도해 주세요.')));
    } finally {
      if (mounted) setState(() => _removing.remove(drink.id));
    }
  }

  /// Saves again what [_remove] took out; the list, still on screen, is
  /// read again, where the bottle comes back as the newest saved.
  Future<void> _restore(
    CatalogDrink drink,
    SavedDrinksGateway gateway,
    ScaffoldMessengerState? messenger,
  ) async {
    try {
      await gateway.save(drink.id);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(appSnackBar('내 술 저장고에 다시 저장했어요.', success: true));
      if (mounted) unawaited(_load());
    } catch (error) {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          appSnackBar(failureLine(error, '저장하지 못했어요. 다시 시도해 주세요.')),
        );
    }
  }

  bool get _hasMore => (_rows?.length ?? 0) < _total;

  void _choose(DrinkType? type) {
    if (type == _type) return;
    setState(() {
      _type = type;
      _rows = null;
    });
    _load();
  }

  /// The next page; a failure leaves the rows shown, says so under them
  /// with its retry, and asks again the next time the end is reached.
  Future<void> _loadMore() async {
    final gateway = widget.gateway;
    final shown = _rows;
    if (gateway == null || shown == null || _loadingMore || !_hasMore) return;
    final request = _request;
    setState(() {
      _loadingMore = true;
      _moreError = null;
    });
    try {
      final page = await gateway.saved(offset: shown.length, kind: _type?.key);
      if (!mounted || request != _request) return;
      setState(() {
        // A page that brings nothing ends the list, whatever the total says.
        _total = page.rows.isEmpty ? shown.length : page.total;
        _rows = <FitListRowView>[...shown, ...page.rows];
      });
    } catch (error) {
      // Shown rows stay; the next scroll to the end asks again.
      if (mounted && request == _request) setState(() => _moreError = error);
    } finally {
      if (mounted && request == _request) setState(() => _loadingMore = false);
    }
  }

  /// The row's right end: the bottle's face, when it has one, then the
  /// filled bookmark that takes it out (the chevron without a way to).
  Widget _trailing(CatalogDrink drink) {
    final Widget end = widget.savedDrinks == null
        ? const Padding(
            padding: EdgeInsets.symmetric(horizontal: AppSpacing.s10),
            child: AppCardArrow(),
          )
        : AppIconButton(
            key: ValueKey<String>('saved-drinks-remove-${drink.id}'),
            onPressed: _removing.contains(drink.id)
                ? null
                : () => _remove(drink),
            tooltip: '내 술 저장고에서 빼기',
            size: AppIconButtonSize.compact,
            child: const SaveMark(saved: true, size: 22),
          );
    final badge = !_hasCards
        ? null
        : _rows
              ?.where((row) => row.drink.id == drink.id)
              .firstOrNull
              ?.verdict
              .badge;
    if (badge == null || TasteFitRowBadge.labelOf(badge) == null) {
      return end;
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[TasteFitRowBadge(badge), end],
    );
  }

  Widget _row(CatalogDrink drink) => BottleRow(
    name: drink.displayName,
    photoUrl: drink.photoUrl,
    kind: DrinkType.fromKey(drink.categoryKey) ?? drink.category.type,
    lines: <Widget>[
      if (drink.nameEn case final english? when english.isNotEmpty)
        Text(
          english,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BottleRow.lineStyle,
        ),
      if (<String>[?drink.styleLabel, ?drink.abvLabel].join(' · ')
          case final facts when facts.isNotEmpty)
        Text(
          facts,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BottleRow.lineStyle,
        ),
    ],
    trailing: _trailing(drink),
    onTap: () => widget.onOpen(drink),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      _filters(),
      const SizedBox(height: AppSpacing.lg),
      Expanded(child: _list()),
    ],
  );

  /// 전체 and one chip for each 주종, as over 나의 용어 사전.
  Widget _filters() => AppTapSlop(
    slop: AppFilterChip.rowTapSlop,
    along: Axis.horizontal,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenX),
      child: Row(
        children: <Widget>[
          for (final (type, label) in <(DrinkType?, String)>[
            (null, '전체'),
            for (final type in DrinkType.values) (type, type.label),
          ]) ...<Widget>[
            AppFilterChip(
              key: ValueKey<String>(
                'saved-drinks-filter-${type?.key ?? 'all'}',
              ),
              label: label,
              filled: true,
              selected: _type == type,
              onPressed: () => _choose(type),
            ),
            const SizedBox(width: AppSpacing.s6),
          ],
        ],
      ),
    ),
  );

  Widget _list() {
    final rows = _rows;
    if (_loadError case final error?) {
      return Center(
        child: AppErrorView(
          title: '내 술 저장고를 불러오지 못했어요',
          error: error,
          onRetry: _load,
        ),
      );
    }
    if (rows == null) return const Center(child: AppLoadingView());
    final drinks = <CatalogDrink>[for (final row in rows) row.drink];
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (_hasMore && isNearScrollEnd(notification)) _loadMore();
        return false;
      },
      child: AppPageScrollView(
        bottomPadding: AppSpacing.xxxl,
        onRefresh: () => _load(pulled: true),
        child: AppContentPadding(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(
                  left: AppSpacing.xs,
                  bottom: AppSpacing.s10,
                ),
                child: Text('총 $_total개', style: AppTextStyles.listCount),
              ),
              ..._listRows(drinks),
            ],
          ),
        ),
      ),
    );
  }

  /// The rows under the count, or what stands in their place.
  List<Widget> _listRows(List<CatalogDrink> drinks) {
    if (drinks.isEmpty && _hasMore) {
      // Its bottles may be on a page that has not come yet.
      return <Widget>[
        switch (_moreError) {
          final error? when !_loadingMore => AppErrorView(
            title: '내 술 저장고를 불러오지 못했어요',
            error: error,
            onRetry: _loadMore,
          ),
          _ => const AppLoadingView(),
        },
      ];
    }
    if (drinks.isEmpty) {
      // The same words whether nothing is saved or nothing of this 주종.
      return <Widget>[
        AppEmptyView(
          icon: AppIconAsset.search,
          message: '내 술 저장고에 아직 술이 없어요.\n마음에 드는 술을 찾아 책갈피를 눌러 저장해 보세요.',
          action: switch (widget.onFindDrinks) {
            final onFindDrinks? => AppSectionAction(
              key: const ValueKey<String>('saved-drinks-find'),
              label: '내게 맞는 술 찾기',
              large: true,
              onPressed: onFindDrinks,
            ),
            null => null,
          },
        ),
      ];
    }
    return <Widget>[
      AppCard(
        key: const ValueKey<String>('saved-drinks-list'),
        children: <Widget>[
          for (final drink in drinks) _row(drink),
          if (_loadingMore) const AppLoadingView(compact: true),
        ],
      ),
      // A next page that failed says so under the rows, with its retry: a
      // short list cannot be scrolled to its end to ask again.
      if (_moreError case final error?
          when _hasMore && !_loadingMore) ...<Widget>[
        const SizedBox(height: AppSpacing.lg),
        AppCardError(
          key: const ValueKey<String>('saved-drinks-more-error'),
          message: '내 술 저장고를 불러오지 못했어요. 잠시 후 다시 시도해 주세요.',
          error: error,
          onRetry: _loadMore,
        ),
      ],
    ];
  }
}
