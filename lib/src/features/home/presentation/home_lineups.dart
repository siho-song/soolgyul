import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/catalog/drink_type.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_surface.dart';
import '../../taste_fit/data/taste_fit_gateway.dart';

/// The home's 인기 라인업 as the server lists them: what was last read at
/// once (warmed while the app loaded, [RemembersLineups]), then what the
/// server says now; nothing when they could not be read, since the home
/// stands without them. A card opens its list through [onOpen].
class HomeLineupsSection extends StatefulWidget {
  const HomeLineupsSection({
    required this.gateway,
    required this.onOpen,
    super.key,
  });

  final TasteFitGateway gateway;
  final ValueChanged<LineupCard> onOpen;

  @override
  State<HomeLineupsSection> createState() => _HomeLineupsSectionState();
}

class _HomeLineupsSectionState extends State<HomeLineupsSection> {
  late List<LineupCard> _lineups =
      switch (widget.gateway) {
        final RemembersLineups remembers => remembers.rememberedLineups,
        _ => null,
      } ??
      const <LineupCard>[];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(HomeLineupsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.gateway != widget.gateway) unawaited(_load());
  }

  Future<void> _load() async {
    final gateway = widget.gateway;
    try {
      final lineups = await gateway.lineups();
      if (mounted && gateway == widget.gateway) {
        setState(() => _lineups = lineups);
      }
    } on TasteFitGatewayException {
      // The cards are left out; the home is read again when it opens next.
    }
  }

  @override
  Widget build(BuildContext context) =>
      HomeLineups(lineups: _lineups, onOpen: widget.onOpen);
}

/// The 인기 라인업 of each 주종 on the home, two cards to a row, so a
/// member with no bottle at hand has drinks to check at once.
class HomeLineups extends StatelessWidget {
  const HomeLineups({required this.lineups, required this.onOpen, super.key});

  final List<LineupCard> lineups;
  final ValueChanged<LineupCard> onOpen;

  static const String title = '인기 술, 내 입맛 1등은?';
  static const String note = '지금 많이 마시는 술로 바로 확인';

  @override
  Widget build(BuildContext context) {
    if (lineups.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xxl),
      child: AppSection(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(title, style: AppTextStyles.sectionTitle),
            const SizedBox(height: AppSpacing.xxs),
            const Text(note, style: AppTextStyles.caption),
            const SizedBox(height: AppSpacing.md),
            for (var row = 0; row < lineups.length; row += 2) ...<Widget>[
              if (row > 0) const SizedBox(height: AppSpacing.sm),
              // Two cards side by side, each as tall as the taller.
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(child: _card(lineups[row])),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: row + 1 < lineups.length
                          ? _card(lineups[row + 1])
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _card(LineupCard lineup) => _LineupCard(
    key: ValueKey<String>('home-lineup-${lineup.key}'),
    lineup: lineup,
    onPressed: () => onOpen(lineup),
  );
}

/// A lineup as a pastel card: its 주종 and note at the top left, and the
/// 주종's official icon tilted into the bottom-right corner. Every card
/// takes the same height so the 2×2 rows stand even.
class _LineupCard extends StatelessWidget {
  const _LineupCard({required this.lineup, required this.onPressed, super.key});

  final LineupCard lineup;
  final VoidCallback onPressed;

  static const double height = 124;

  /// The icon's side, and how far it tilts towards the corner (radians).
  static const double _iconSize = 74;
  static const double _iconTilt = -0.12;

  /// Each 주종's pastel card and its official icon; any key this app does
  /// not know keeps the plain warm sand with no icon.
  static ({Color tint, String? icon}) styleOf(DrinkType kind) =>
      switch (kind.key) {
        'whisky' => (
          tint: AppColors.lineupWhisky,
          icon: 'assets/icons/drinks/whisky.webp',
        ),
        'sake' => (
          tint: AppColors.lineupSake,
          icon: 'assets/icons/drinks/sake.webp',
        ),
        'wine' => (
          tint: AppColors.lineupWine,
          icon: 'assets/icons/drinks/wine.webp',
        ),
        'korean_traditional' => (
          tint: AppColors.lineupTraditional,
          icon: 'assets/icons/drinks/traditional.webp',
        ),
        _ => (tint: AppColors.warmSandSoft, icon: null),
      };

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.card);
    final style = styleOf(lineup.kind);
    return Semantics(
      button: true,
      label: '${lineup.kind.label}, ${lineup.note}',
      excludeSemantics: true,
      child: Material(
        color: style.tint,
        shape: RoundedRectangleBorder(borderRadius: radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: radius,
          onTap: onPressed,
          child: SizedBox(
            height: height,
            child: Stack(
              children: <Widget>[
                if (style.icon case final icon?)
                  Positioned(
                    right: AppSpacing.xs,
                    bottom: -AppSpacing.sm,
                    child: Transform.rotate(
                      angle: _iconTilt,
                      child: Image.asset(
                        icon,
                        key: ValueKey<String>('home-lineup-icon-${lineup.key}'),
                        height: _iconSize,
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.s14,
                    AppSpacing.sm,
                    AppSpacing.md,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        lineup.kind.label,
                        style: AppTextStyles.cardTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        lineup.note,
                        style: AppTextStyles.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
