import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_surface.dart';
import '../../recording/presentation/widgets/drink_result_photo.dart';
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

  /// How many bottle photos a card shows.
  static const int photosShown = 3;

  /// How tall a card draws its bottles.
  static const double photoHeight = 84;

  /// A card's bottle photo as the card decodes it, so one warmed ahead is
  /// the one the card finds.
  static ImageProvider photoFor(String url, {required double pixelRatio}) =>
      DrinkResultPhoto.imageFor(url, pixelRatio: pixelRatio, size: photoHeight);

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

/// A lineup as a white bento card: the 주종, what the bottles are and how
/// many, with the first bottles in a warm sand tray beside them.
class _LineupCard extends StatelessWidget {
  const _LineupCard({required this.lineup, required this.onPressed, super.key});

  final LineupCard lineup;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.compactCard);
    final count = '${lineup.count}병';
    return Semantics(
      button: true,
      label: '${lineup.kind.label}, ${lineup.note}, $count',
      excludeSemantics: true,
      child: Material(
        color: AppColors.surfaceCard,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: AppColors.borderSubtle),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: radius,
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        lineup.kind.label,
                        style: AppTextStyles.cardTitle,
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        lineup.note,
                        style: AppTextStyles.caption.copyWith(fontSize: 12),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(count, style: AppTextStyles.labelSmall),
                    ],
                  ),
                ),
                if (lineup.photos.isNotEmpty) ...<Widget>[
                  const SizedBox(width: AppSpacing.xs),
                  _LineupBottleTray(photos: lineup.photos),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The sand box a lineup draws its first bottles in.
class _LineupBottleTray extends StatelessWidget {
  const _LineupBottleTray({required this.photos});

  final List<String> photos;

  static const double _width = 64;
  static const double _height = 64;
  static const double _bottleHeight = 48;

  @override
  Widget build(BuildContext context) => Container(
    width: _width,
    height: _height,
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
    decoration: BoxDecoration(
      color: AppColors.warmSand,
      borderRadius: BorderRadius.circular(AppRadii.md),
    ),
    clipBehavior: Clip.antiAlias,
    child: _LineupBottles(photos: photos, height: _bottleHeight),
  );
}

/// The first bottles of a lineup standing in a row, with no frame round
/// each. The photos are cut-outs with empty sides, so each is drawn wider
/// than its share of the tray and the empty sides overlap.
class _LineupBottles extends StatelessWidget {
  const _LineupBottles({
    required this.photos,
    this.height = HomeLineups.photoHeight,
  });

  final List<String> photos;
  final double height;

  @override
  Widget build(BuildContext context) {
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    // The photo files are 512×640.
    final width = height * 512 / 640;
    return SizedBox(
      height: height,
      child: Row(
        children: <Widget>[
          for (final url in photos.take(HomeLineups.photosShown))
            Expanded(
              child: OverflowBox(
                minWidth: width,
                maxWidth: width,
                minHeight: height,
                maxHeight: height,
                child: Image(
                  image: HomeLineups.photoFor(url, pixelRatio: pixelRatio),
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
