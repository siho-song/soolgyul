import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/catalog/drink_type.dart';
import '../../../core/format/dates.dart';
import '../../../design/app_tokens.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_icon_button.dart';
import '../../../widgets/app_paper.dart';
import '../../../widgets/app_section_action.dart';
import '../../../widgets/app_star_rating.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_top_bar.dart';
import '../../friends/data/friends_words.dart';
import '../../friends/data/share_gateway.dart';
import 'widgets/bottle_tile.dart';

/// 내 노트함: the records the member keeps close, newest first, each with
/// the member's stars, the record's date and a share button. A row opens its
/// record, where the bookmark takes it out; the list reads again whenever
/// [changes] fires. Empty, it says so and offers the way to the records.
class FavoriteDrinksScreen extends StatefulWidget {
  const FavoriteDrinksScreen({
    required this.gateway,
    required this.onShare,
    required this.onOpen,
    required this.changes,
    this.onOpenRecords,
    super.key,
  });

  final ShareGateway gateway;

  /// Opens the share sheet of the record.
  final ValueChanged<String> onShare;

  /// Opens the record's own screen.
  final ValueChanged<FavoriteDrink> onOpen;

  /// Fires when a record was put in or taken out.
  final Listenable changes;

  /// Leaves for the 기록 tab, where a record's bookmark puts it in; null shows
  /// no button.
  final VoidCallback? onOpenRecords;

  @override
  State<FavoriteDrinksScreen> createState() => _FavoriteDrinksScreenState();
}

class _FavoriteDrinksScreenState extends State<FavoriteDrinksScreen> {
  List<FavoriteDrink>? _drinks;
  Object? _failure;

  @override
  void initState() {
    super.initState();
    widget.changes.addListener(_changed);
    unawaited(_load());
  }

  @override
  void dispose() {
    widget.changes.removeListener(_changed);
    super.dispose();
  }

  void _changed() => unawaited(_load());

  Future<void> _load() async {
    try {
      final drinks = await widget.gateway.favorites();
      if (mounted) {
        setState(() {
          _drinks = drinks;
          _failure = null;
        });
      }
    } catch (error) {
      if (mounted && _drinks == null) setState(() => _failure = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final drinks = _drinks;
    return AppPaperScaffold(
      appBar: AppTopBar.back(
        title: ShareWords.favoritesTitle,
        onPressed: () => Navigator.of(context).pop(),
      ),
      body: SafeArea(
        top: false,
        child: switch ((drinks, _failure)) {
          (null, final failure?) => AppErrorView(
            title: ShareWords.favoritesLoadFailed,
            error: failure,
            onRetry: () {
              setState(() => _failure = null);
              unawaited(_load());
            },
          ),
          (null, null) => const AppLoadingView(),
          (final drinks?, _) when drinks.isEmpty => Center(
            child: AppEmptyView(
              message: ShareWords.favoritesEmpty,
              actionGap: AppSpacing.md,
              action: switch (widget.onOpenRecords) {
                final open? => AppSectionAction(
                  key: const ValueKey<String>('favorites-to-records'),
                  label: ShareWords.favoritesToRecords,
                  large: true,
                  onPressed: open,
                ),
                null => null,
              },
            ),
          ),
          (final drinks?, _) => ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenX,
              AppSpacing.s14,
              AppSpacing.screenX,
              AppSpacing.massive,
            ),
            children: <Widget>[
              AppCard(
                children: <Widget>[
                  for (final item in drinks)
                    _FavoriteRow(
                      item: item,
                      onShare: () => widget.onShare(item.recordId),
                      onOpen: () => widget.onOpen(item),
                    ),
                ],
              ),
            ],
          ),
        },
      ),
    );
  }
}

class _FavoriteRow extends StatelessWidget {
  const _FavoriteRow({
    required this.item,
    required this.onShare,
    required this.onOpen,
  });

  final FavoriteDrink item;
  final VoidCallback onShare;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final rating = item.rating;
    final drink = item.drink;
    return BottleRow(
      key: ValueKey<String>('favorite-${drink.id}'),
      name: drink.name,
      photoUrl: drink.photoUrl,
      kind: DrinkType.fromKey(drink.categoryKey),
      lines: <Widget>[
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            if (rating != null) ...<Widget>[
              const AppStarRating.single(),
              const SizedBox(width: AppSpacing.xs),
              Text(
                AppStarRating.ratingLabel(rating.toDouble()),
                style: BottleRow.lineStyle.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const Text(' · ', style: BottleRow.lineStyle),
            ],
            Text(
              formatDotDate(item.recordedAt.toLocal()),
              style: BottleRow.lineStyle,
            ),
          ],
        ),
      ],
      trailing: AppIconButton(
        key: ValueKey<String>('favorite-share-${drink.id}'),
        tooltip: ShareWords.shareTooltip,
        onPressed: onShare,
        size: AppIconButtonSize.compact,
        tone: AppIconButtonTone.neutral,
        icon: AppIconAsset.share,
      ),
      onTap: onOpen,
    );
  }
}
