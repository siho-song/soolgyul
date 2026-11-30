import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_surface.dart';
import '../../../widgets/kept_text.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../recording/presentation/widgets/drink_result_photo.dart';
import '../../taste_fit/data/recent_fit_drinks.dart';
import '../../taste_fit/data/taste_fit_gateway.dart';
import '../../taste_fit/data/taste_fit_verdict.dart';
import '../../taste_fit/presentation/widgets/taste_fit_badge.dart';

/// 최근 찾은 술 on the home: the bottles whose fit page the member opened,
/// newest first, side by side. A bottle opens its fit page again; 전체 지우기
/// empties the list. Each bottle carries the face the member's cards give it
/// now. With nothing to show (no bottle yet, not signed in, or the list did
/// not load) the section and its line are not there at all.
class RecentFitDrinksSection extends StatefulWidget {
  const RecentFitDrinksSection({
    required this.gateway,
    required this.onOpen,
    this.tasteFitGateway,
    this.revision = 0,
    super.key,
  });

  final RecentFitDrinks gateway;
  final ValueChanged<CatalogDrink> onOpen;

  /// Judges the bottles against the member's cards; `null` shows no faces.
  final TasteFitGateway? tasteFitGateway;

  /// Changes when a fit page was opened or a record saved, so the list and
  /// its faces load again.
  final int revision;

  static const title = '최근 찾은 술';
  static const clearLabel = '전체 지우기';
  static const double _photoSize = 96;

  @override
  State<RecentFitDrinksSection> createState() => _RecentFitDrinksSectionState();
}

class _RecentFitDrinksSectionState extends State<RecentFitDrinksSection> {
  List<CatalogDrink> _drinks = const <CatalogDrink>[];
  Map<String, TasteFitBadge> _badges = const <String, TasteFitBadge>{};
  int _request = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(RecentFitDrinksSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.gateway != oldWidget.gateway ||
        widget.revision != oldWidget.revision) {
      unawaited(_load());
    }
  }

  /// A list that fails to load leaves what was shown.
  Future<void> _load() async {
    final request = ++_request;
    try {
      final drinks = await widget.gateway.recentFitDrinks();
      if (!mounted || request != _request) return;
      setState(() => _drinks = drinks);
      unawaited(_judge(drinks, request));
    } catch (_) {
      // The home goes on without it.
    }
  }

  /// The faces of [drinks] as the member's cards stand now; a call that
  /// fails leaves the bottles without them.
  Future<void> _judge(List<CatalogDrink> drinks, int request) async {
    final gateway = widget.tasteFitGateway;
    if (gateway == null || drinks.isEmpty) return;
    try {
      final response = await gateway.judge(<String>[
        for (final drink in drinks) drink.id,
      ]);
      if (!mounted || request != _request) return;
      setState(() {
        _badges = response.hasCards
            ? <String, TasteFitBadge>{
                for (final verdict in response.verdicts.values)
                  verdict.productId: verdict.badge,
              }
            : const <String, TasteFitBadge>{};
      });
    } on TasteFitGatewayException {
      // The bottles stay without faces.
    }
  }

  /// Empties the list at once; a call that fails brings it back.
  Future<void> _clear() async {
    final shown = _drinks;
    ++_request;
    setState(() => _drinks = const <CatalogDrink>[]);
    try {
      await widget.gateway.clearRecentFitDrinks();
    } catch (_) {
      if (mounted) setState(() => _drinks = shown);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_drinks.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const AppSectionRule(),
        AppSection(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Expanded(
                    child: Text(
                      RecentFitDrinksSection.title,
                      style: AppTextStyles.sectionTitle,
                    ),
                  ),
                  TextButton(
                    key: const ValueKey<String>('home-recent-clear'),
                    onPressed: () => unawaited(_clear()),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.textTertiary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                      ),
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      RecentFitDrinksSection.clearLabel,
                      style: AppTextStyles.caption,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              // Sized by the tiles, so a name in large letters still fits.
              SingleChildScrollView(
                key: const ValueKey<String>('home-recent-list'),
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (final (index, drink) in _drinks.indexed) ...<Widget>[
                      if (index > 0) const SizedBox(width: AppSpacing.md),
                      _RecentDrinkTile(
                        drink: drink,
                        badge: _badges[drink.id],
                        onTap: () => widget.onOpen(drink),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One bottle: its photo with the face at the corner, and its name under it.
class _RecentDrinkTile extends StatelessWidget {
  const _RecentDrinkTile({
    required this.drink,
    required this.badge,
    required this.onTap,
  });

  final CatalogDrink drink;
  final TasteFitBadge? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const size = RecentFitDrinksSection._photoSize;
    final face = badge;
    return Semantics(
      button: true,
      label: [
        drink.displayName,
        if (face != null) ?TasteFitRowBadge.labelOf(face),
      ].join(', '),
      excludeSemantics: true,
      child: GestureDetector(
        key: ValueKey<String>('home-recent-${drink.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: size,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  DrinkResultPhoto(
                    url: drink.photoUrl,
                    selected: false,
                    size: size,
                  ),
                  if (face != null && face != TasteFitBadge.noInfo)
                    Positioned(
                      right: -6,
                      top: -6,
                      child: TasteFitBadgeIcon(face, size: 26),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.s6),
              // A long name breaks between its words, not inside one.
              KeptText(
                drink.displayName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
