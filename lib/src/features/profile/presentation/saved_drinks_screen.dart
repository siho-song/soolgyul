import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/catalog/drink_type.dart';
import '../../../design/app_layout.dart';
import '../../../design/app_tokens.dart';
import '../../../widgets/app_filter_chip.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_tap_slop.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../recording/presentation/widgets/drink_search_results.dart';
import '../../taste_fit/data/taste_fit_gateway.dart';
import '../../taste_fit/presentation/widgets/taste_fit_badge.dart';

/// 저장한 술: the bottles the reader saved from the fit page, newest first,
/// listed like search results. The chips over the list ask the server for
/// the bottles of one 주종. Each row carries the face the server gives the
/// bottle from the reader's cards as they stand now, not the one it had
/// when it was saved. A row opens the bottle's fit page, where the heart
/// takes it out again.
class SavedDrinksScreen extends StatefulWidget {
  const SavedDrinksScreen({
    required this.onOpen,
    this.gateway,
    this.revision = 0,
    this.recordsRevision = 0,
    super.key,
  });

  /// The saved drinks with their faces; `null` shows an empty list
  /// (previews and tests).
  final TasteFitGateway? gateway;
  final ValueChanged<CatalogDrink> onOpen;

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

  Future<void> _load() async {
    final gateway = widget.gateway;
    final request = ++_request;
    if (gateway == null) {
      setState(() => _rows = const <FitListRowView>[]);
      return;
    }
    setState(() {
      _loadError = null;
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
      setState(() {
        _rows = null;
        _loadError = error;
      });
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

  /// The next page; a failure leaves the rows shown and asks again the next
  /// time the end is reached.
  Future<void> _loadMore() async {
    final gateway = widget.gateway;
    final shown = _rows;
    if (gateway == null || shown == null || _loadingMore || !_hasMore) return;
    final request = _request;
    setState(() => _loadingMore = true);
    try {
      final page = await gateway.saved(offset: shown.length, kind: _type?.key);
      if (!mounted || request != _request) return;
      setState(() {
        // A page that brings nothing ends the list, whatever the total says.
        _total = page.rows.isEmpty ? shown.length : page.total;
        _rows = <FitListRowView>[...shown, ...page.rows];
      });
    } catch (_) {
      // Shown rows stay; the next scroll to the end asks again.
    } finally {
      if (mounted && request == _request) setState(() => _loadingMore = false);
    }
  }

  /// The row's right end: the bottle's face, when it has one, then the
  /// chevron.
  Widget _trailing(CatalogDrink drink) {
    const chevron = AppIcon(
      AppIconAsset.next,
      size: AppSizes.iconMd,
      color: AppColors.textSecondary,
    );
    final badge = !_hasCards
        ? null
        : _rows
              ?.where((row) => row.drink.id == drink.id)
              .firstOrNull
              ?.verdict
              .badge;
    if (badge == null || TasteFitRowBadge.labelOf(badge) == null) {
      return chevron;
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        TasteFitRowBadge(badge),
        const SizedBox(width: AppSpacing.sm),
        chevron,
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      _filters(),
      const SizedBox(height: AppSpacing.xl),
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
              selected: _type == type,
              onPressed: () => _choose(type),
            ),
            const SizedBox(width: AppSpacing.sm),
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
          title: '저장한 술을 불러오지 못했어요',
          error: error,
          onRetry: _load,
        ),
      );
    }
    if (rows == null) return const Center(child: AppLoadingView());
    final drinks = <CatalogDrink>[for (final row in rows) row.drink];
    if (drinks.isEmpty) {
      // The same words whether nothing is saved or nothing of this 주종.
      return const Center(
        child: AppEmptyView(
          icon: AppIconAsset.search,
          message: '저장한 술이 아직 없어요.\n내게 맞는 술 찾기에서 하트를 눌러 담아 보세요.',
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!AppLayout.isViewportReady(constraints)) {
          return const SizedBox.shrink();
        }
        final horizontalPadding = AppScreenLayout.fromConstraints(
          constraints,
        ).horizontalPadding;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            0,
            horizontalPadding,
            AppSpacing.sm,
          ),
          // The list is as tall as its rows; the page scrolls it and asks
          // for the next page near its end.
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (_hasMore && isNearScrollEnd(notification)) _loadMore();
              return false;
            },
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: DrinkSearchResults(
                key: const ValueKey<String>('saved-drinks-list'),
                drinks: List<DrinkSelection>.unmodifiable(
                  drinks.map(DrinkSelection.catalogMatch),
                ),
                selectedDrink: null,
                onDrinkSelected: (selection) =>
                    widget.onOpen(selection.catalogDrink),
                trailingBuilder: _trailing,
                loadingMore: _loadingMore,
              ),
            ),
          ),
        );
      },
    );
  }
}
