import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/format/dates.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_paper.dart';
import '../../../widgets/app_section_action.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/app_top_bar.dart';
import '../../friends/data/friends_words.dart';
import '../../friends/data/share_gateway.dart';
import '../../recording/presentation/widgets/drink_result_photo.dart';

/// 내 노트함: the records the member keeps close, newest first, each with
/// the member's stars, the record's date and a share button. A row opens its
/// record, where the heart takes it out; the list reads again whenever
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

  /// Leaves for the 기록 tab, where a record's heart puts it in; null shows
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
          (final drinks?, _) => ListView.separated(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenX,
              AppSpacing.xs,
              AppSpacing.screenX,
              AppSpacing.massive,
            ),
            itemCount: drinks.length,
            separatorBuilder: (_, _) => const Divider(
              height: 1,
              thickness: 1,
              color: AppColors.borderSubtle,
            ),
            itemBuilder: (context, index) => _FavoriteRow(
              item: drinks[index],
              onShare: () => widget.onShare(drinks[index].recordId),
              onOpen: () => widget.onOpen(drinks[index]),
            ),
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
    return InkWell(
      key: ValueKey<String>('favorite-${item.drink.id}'),
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Row(
          children: <Widget>[
            DrinkThumb(url: item.drink.photoUrl),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    item.drink.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.socialName,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xxs),
                    child: Row(
                      children: <Widget>[
                        if (rating != null) ...<Widget>[
                          StarsLine(rating),
                          const SizedBox(width: AppSpacing.sm),
                        ],
                        Text(
                          formatDotDate(item.recordedAt.toLocal()),
                          style: AppTextStyles.caption,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              key: ValueKey<String>('favorite-share-${item.drink.id}'),
              tooltip: ShareWords.shareTooltip,
              onPressed: onShare,
              icon: const AppIcon(
                AppIconAsset.share,
                size: AppSizes.iconMd,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The member's stars as one small line: a star and the number.
class StarsLine extends StatelessWidget {
  const StarsLine(this.rating, {super.key});

  final num rating;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      const AppIcon(
        AppIconAsset.starFill,
        size: 14,
        color: AppColors.actionPrimary,
      ),
      const SizedBox(width: AppSpacing.xs),
      Text(
        rating == rating.roundToDouble()
            ? '${rating.toInt()}'
            : rating.toStringAsFixed(1),
        style: AppTextStyles.caption,
      ),
    ],
  );
}

/// A drink's small square photo; the placeholder without one.
class DrinkThumb extends StatelessWidget {
  const DrinkThumb({required this.url, super.key});

  final String? url;

  static const size = 52.0;

  @override
  Widget build(BuildContext context) =>
      DrinkResultPhoto(url: url, selected: false, size: size);
}
