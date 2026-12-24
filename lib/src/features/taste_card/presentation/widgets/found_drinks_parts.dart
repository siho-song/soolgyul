import 'package:flutter/material.dart';

import '../../../../core/catalog/drink_type.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../design/start_flow_tokens.dart';
import '../../../../widgets/app_filter_chip.dart';
import '../../../../widgets/app_state_view.dart';
import '../../../../widgets/kept_text.dart';
import '../../../catalog/data/catalog_drink.dart';
import '../../../recording/presentation/widgets/drink_result_photo.dart';
import '../../../taste_fit/data/taste_fit_gateway.dart';
import '../../../taste_fit/data/taste_fit_verdict.dart';
import '../../../taste_fit/presentation/widgets/taste_fit_badge.dart';
import '../../data/visitor_ranking.dart';

/// The title and the line under it, at the top of what was found.
class FoundDrinksHeading extends StatelessWidget {
  const FoundDrinksHeading({
    required this.title,
    required this.line,
    super.key,
  });

  final String title;
  final String line;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.screenX,
      AppSpacing.xxl,
      AppSpacing.screenX,
      AppSpacing.md,
    ),
    child: Column(
      children: <Widget>[
        KeptText(title, textAlign: TextAlign.center, style: StartFlow.title),
        const SizedBox(height: AppSpacing.s6),
        KeptText(line, textAlign: TextAlign.center, style: StartFlow.note),
      ],
    ),
  );
}

/// The price bands as one scrolling row.
class FoundPriceBands extends StatelessWidget {
  const FoundPriceBands({required this.ranking, super.key});

  final VisitorRanking ranking;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: ValueKey<String>('price-bands:${ranking.kind.key}'),
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.socialX),
    child: Row(
      children: <Widget>[
        for (final (index, band) in ranking.bands.indexed) ...<Widget>[
          if (index > 0) const SizedBox(width: AppSpacing.sm),
          AppFilterChip(
            key: ValueKey<String>('price-band:${band.key}'),
            label: band.label,
            selected: band.key == ranking.band,
            filled: true,
            tall: true,
            onPressed: () => ranking.chooseBand(band.key),
          ),
        ],
      ],
    ),
  );
}

/// The first [places] bottles of what is chosen on one white card, or why
/// there are none. [faces] draws each verdict's face over its word, with
/// smaller photos.
class FoundDrinksCard extends StatelessWidget {
  const FoundDrinksCard({
    required this.ranking,
    required this.places,
    this.faces = false,
    super.key,
  });

  final VisitorRanking ranking;
  final int places;
  final bool faces;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.surfaceCard,
      borderRadius: BorderRadius.circular(AppRadii.listCard),
      border: Border.all(color: StartFlow.cardEdge),
    ),
    child: Padding(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: faces ? AppSpacing.sm : AppSpacing.s6,
      ),
      child: _content(),
    ),
  );

  Widget _content() {
    if (ranking.failed) {
      return _FoundNotice(
        key: const ValueKey<String>('visitor-ranking-failed'),
        text: '순위를 불러오지 못했어요.\n잠시 후 다시 시도해 주세요.',
        onRetry: ranking.retry,
      );
    }
    final rows = ranking.rows;
    if (rows == null) {
      return const SizedBox(
        height: 280,
        child: Center(child: AppLoadingView(compact: true)),
      );
    }
    if (rows.isEmpty) {
      return const _FoundNotice(
        key: ValueKey<String>('visitor-ranking-none'),
        text: '이 가격대에서는 아직 골라 드릴 술이 없어요.\n다른 가격대를 골라 보세요.',
      );
    }
    return Column(
      children: <Widget>[
        for (final (index, row) in rows.take(places).indexed) ...<Widget>[
          if (index > 0 && !faces)
            const Divider(height: 1, color: StartFlow.cardEdge),
          _FoundDrink(
            key: ValueKey<String>('visitor-ranked:${row.drink.id}'),
            place: index + 1,
            row: row,
            kind: ranking.kind,
            guessed: ranking.guessing,
            face: faces,
          ),
        ],
      ],
    );
  }
}

class _FoundNotice extends StatelessWidget {
  const _FoundNotice({required this.text, this.onRetry, super.key});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.massive),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        KeptText(
          text,
          textAlign: TextAlign.center,
          style: AppTextStyles.modalBody,
        ),
        if (onRetry case final retry?)
          TextButton(
            onPressed: retry,
            child: const Text('다시 시도', style: StartFlow.promise),
          ),
      ],
    ),
  );
}

class _FoundDrink extends StatelessWidget {
  const _FoundDrink({
    required this.place,
    required this.row,
    required this.kind,
    required this.guessed,
    required this.face,
    super.key,
  });

  final int place;
  final FitListRowView row;
  final DrinkType kind;
  final bool guessed;
  final bool face;

  @override
  Widget build(BuildContext context) {
    final drink = row.drink;
    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: face ? AppSpacing.md : AppSpacing.s14,
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: AppSpacing.xxl,
            child: Text(
              '$place',
              semanticsLabel: '$place위',
              style: place == 1
                  ? StartFlow.place.copyWith(color: AppColors.actionPrimary)
                  : StartFlow.place,
            ),
          ),
          if (face)
            DrinkResultPhoto.tile(url: drink.photoUrl, kind: kind)
          else
            _TallPhoto(drink: drink, kind: kind),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                KeptText(
                  drink.displayName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: StartFlow.drinkName,
                ),
                if (drink.styleLabel case final style?)
                  Text(
                    style,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: StartFlow.drinkKind,
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          if (face)
            TasteFitRowBadge(row.verdict.badge)
          else
            _FitPill(badge: row.verdict.badge, guessed: guessed),
        ],
      ),
    );
  }
}

/// A bottle's photo standing on a tall rounded tile; without one, the
/// picture of its 주종 on that 주종's colour.
class _TallPhoto extends StatelessWidget {
  const _TallPhoto({required this.drink, required this.kind});

  final CatalogDrink drink;
  final DrinkType kind;

  @override
  Widget build(BuildContext context) {
    final url = drink.photoUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.control),
      child: SizedBox(
        width: StartFlow.photoWidth,
        height: StartFlow.photoHeight,
        child: url == null
            ? FittedBox(
                fit: BoxFit.cover,
                child: DrinkResultPhoto.tile(url: null, kind: kind),
              )
            : Image(
                image: DrinkResultPhoto.imageFor(
                  url,
                  pixelRatio: MediaQuery.devicePixelRatioOf(context),
                  size: StartFlow.photoHeight,
                ),
                fit: BoxFit.contain,
                // A photo on white takes the tile's colour, so no box shows.
                color: StartFlow.photoGround,
                colorBlendMode: BlendMode.modulate,
                frameBuilder: (_, photo, _, _) =>
                    ColoredBox(color: StartFlow.photoGround, child: photo),
                errorBuilder: (_, _, _) => FittedBox(
                  fit: BoxFit.cover,
                  child: DrinkResultPhoto.tile(url: null, kind: kind),
                ),
              ),
      ),
    );
  }
}

/// The verdict as a word alone. A bottle of another 주종 than the record's
/// is only guessed at, and says so.
class _FitPill extends StatelessWidget {
  const _FitPill({required this.badge, required this.guessed});

  final TasteFitBadge badge;
  final bool guessed;

  @override
  Widget build(BuildContext context) {
    final guess =
        guessed &&
        (badge == TasteFitBadge.star || badge == TasteFitBadge.neutral);
    final label = guess ? '맞을 것 같은' : TasteFitRowBadge.pillLabelOf(badge);
    if (label == null) return const SizedBox.shrink();
    final (fill, ink) = TasteFitColors.pillOf(
      guess ? TasteFitBadge.unfamiliar : badge,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadii.chip),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s10,
          vertical: AppSpacing.xs,
        ),
        child: Text(
          label,
          maxLines: 1,
          style: AppTextStyles.labelSmall.copyWith(color: ink),
        ),
      ),
    );
  }
}
