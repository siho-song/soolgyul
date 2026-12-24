import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../../core/catalog/drink_type.dart';
import '../../../catalog/data/catalog_drink.dart';
import 'drink_list_card.dart';
import 'drink_result_photo.dart';
import '../../../../widgets/app_state_view.dart';

/// The rows of a search or a suggestion list on one white card, which ends
/// under its last row and scrolls with it.
/// The photos of the first rows are asked for together as soon as the rows
/// are known, without waiting for each row to be laid out.
class DrinkSearchResults extends StatefulWidget {
  const DrinkSearchResults({
    required this.drinks,
    required this.selectedDrink,
    required this.onDrinkSelected,
    this.scrollable = false,
    this.trailingBuilder,
    this.firstRowBuilder,
    this.onEndReached,
    this.loadingMore = false,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  final List<DrinkSelection> drinks;
  final DrinkSelection? selectedDrink;
  final ValueChanged<DrinkSelection> onDrinkSelected;
  final bool scrollable;

  /// What a row shows at its right; nothing without it.
  final Widget Function(CatalogDrink drink)? trailingBuilder;

  /// Wraps the first row, for the home's tour to light it.
  final Widget Function(DrinkSelection drink, Widget row)? firstRowBuilder;

  /// Called when a scrollable list nears its end, to fetch the next page.
  final VoidCallback? onEndReached;

  /// Shows a spinner row under the last result while the next page loads.
  final bool loadingMore;

  /// Around the card, inside the scroll, so its shadow is not cut off.
  final EdgeInsets padding;

  /// About as many rows as a phone shows at once.
  static const firstScreenRows = 8;

  @override
  State<DrinkSearchResults> createState() => _DrinkSearchResultsState();
}

class _DrinkSearchResultsState extends State<DrinkSearchResults> {
  /// The photos last asked for; the list is rebuilt on every key typed and
  /// asks again only when its first rows change.
  List<String> _warmedPhotos = const <String>[];

  /// Goes up each time the rows are replaced rather than added to. The
  /// list is keyed by it, so a new answer starts at its top while a next
  /// page leaves the reader where they were.
  int _answer = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _warmFirstPhotos();
  }

  @override
  void didUpdateWidget(covariant DrinkSearchResults oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_continues(oldWidget.drinks)) _answer += 1;
    _warmFirstPhotos();
  }

  /// Whether the rows now shown are [before]'s, with or without more after.
  bool _continues(List<DrinkSelection> before) {
    final drinks = widget.drinks;
    if (drinks.length < before.length) return false;
    for (var index = 0; index < before.length; index++) {
      if (drinks[index].catalogId != before[index].catalogId) return false;
    }
    return true;
  }

  void _warmFirstPhotos() {
    final photos = <String>[
      for (final drink in widget.drinks.take(
        DrinkSearchResults.firstScreenRows,
      ))
        ?drink.catalogDrink.photoUrl,
    ];
    if (listEquals(photos, _warmedPhotos)) return;
    _warmedPhotos = photos;
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    for (final url in photos) {
      // A photo that fails here shows its placeholder in the row.
      precacheImage(
        DrinkResultPhoto.imageFor(url, pixelRatio: pixelRatio),
        context,
        onError: (_, _) {},
      );
    }
  }

  /// The row chosen when the list was put on the page, which comes into
  /// view: the search turns back into the page once a row is chosen.
  late final String? _firstSelected = widget.selectedDrink?.catalogId;
  final GlobalKey _firstSelectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.scrollable || _firstSelected == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _firstSelectedKey.currentContext;
      if (row != null) unawaited(Scrollable.ensureVisible(row, alignment: .5));
    });
  }

  @override
  Widget build(BuildContext context) {
    final DrinkSearchResults(:drinks, :scrollable, :loadingMore, :padding) =
        widget;
    if (!scrollable) {
      return Padding(
        padding: padding,
        child: DrinkListCard(
          children: <Widget>[
            for (final drink in drinks) _buildResult(drink),
            if (loadingMore) _loadingRow,
          ],
        ),
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (isNearScrollEnd(notification)) widget.onEndReached?.call();
        return false;
      },
      child: CustomScrollView(
        key: ValueKey<int>(_answer),
        primary: false,
        physics: const ClampingScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: <Widget>[
          SliverPadding(
            padding: padding,
            sliver: DecoratedSliver(
              decoration: DrinkListCard.decoration,
              sliver: SliverPadding(
                padding: DrinkListCard.padding,
                sliver: SliverList.builder(
                  itemCount: drinks.length + (loadingMore ? 1 : 0),
                  itemBuilder: (context, index) => index == drinks.length
                      ? _loadingRow
                      : _buildResult(drinks[index]),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static const Widget _loadingRow = AppLoadingView(compact: true);

  Widget _buildResult(DrinkSelection selection) {
    final drink = selection.catalogDrink;
    final selected = widget.selectedDrink?.catalogId == drink.id;
    final row = DrinkListRow(
      key: !widget.scrollable && drink.id == _firstSelected
          ? _firstSelectedKey
          : null,
      name: drink.displayName,
      facts: <String>[?drink.styleLabel, ?drink.abvLabel].join(' · '),
      photoUrl: drink.photoUrl,
      kind: DrinkType.fromKey(drink.categoryKey) ?? drink.category.type,
      selected: selected,
      onTap: () => widget.onDrinkSelected(selection),
      trailing: widget.trailingBuilder?.call(drink),
    );
    final first = widget.firstRowBuilder;
    return first != null && identical(selection, widget.drinks.first)
        ? first(selection, row)
        : row;
  }
}

/// Whether a scroll has come within a few rows of the end of its list.
bool isNearScrollEnd(ScrollNotification notification) =>
    notification.metrics.axis == Axis.vertical &&
    notification.metrics.extentAfter < 240;
