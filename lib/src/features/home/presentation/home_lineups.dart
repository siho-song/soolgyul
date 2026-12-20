import 'dart:async';

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_icon.dart';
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const AppSectionRule(),
        AppSection(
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
      ],
    );
  }

  Widget _card(LineupCard lineup) => _LineupCard(
    key: ValueKey<String>('home-lineup-${lineup.key}'),
    lineup: lineup,
    onPressed: () => onOpen(lineup),
  );
}

/// A lineup as a white card, which stands out from the paper and from the
/// two ways to find by photo above it: the 주종, how many bottles the list
/// has and that it opens, what the bottles are, and the first bottles.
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
        child: InkWell(
          borderRadius: radius,
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        lineup.kind.label,
                        style: AppTextStyles.cardTitle,
                      ),
                    ),
                    Text(count, style: AppTextStyles.labelSmall),
                    const SizedBox(width: AppSpacing.xxs),
                    const AppIcon(
                      AppIconAsset.next,
                      size: AppSizes.iconXs,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  lineup.note,
                  style: AppTextStyles.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppSpacing.md),
                _LineupBottles(photos: lineup.photos),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The first bottles of a lineup standing in a row on the card, with no
/// frame round each. The photos are cut-outs with empty sides, so each is
/// drawn wider than its share of the card and the empty sides overlap.
class _LineupBottles extends StatelessWidget {
  const _LineupBottles({required this.photos});

  final List<String> photos;

  static const double _height = HomeLineups.photoHeight;

  /// The photo files are 512×640.
  static const double _width = _height * 512 / 640;

  @override
  Widget build(BuildContext context) {
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return SizedBox(
      height: _height,
      child: Row(
        children: <Widget>[
          for (final url in photos.take(HomeLineups.photosShown))
            Expanded(
              child: OverflowBox(
                minWidth: _width,
                maxWidth: _width,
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
