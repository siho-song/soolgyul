import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/catalog/drink_type.dart';
import '../../../design/app_layout.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_chip.dart';
import '../../../widgets/app_colour_icon.dart';
import '../../../widgets/app_page_scroll_view.dart';
import '../../../widgets/app_state_view.dart';
import '../../../widgets/kept_text.dart';
import '../data/my_taste_gateway.dart';
import '../data/my_taste_words.dart';
import 'widgets/taste_cards.dart';
import 'widgets/taste_hero.dart';
import 'widgets/taste_kind_tabs.dart';
import 'widgets/taste_moments_sheet.dart';

/// 내 술 취향: for each 주종 the nickname and the style the member is like,
/// where they like each taste, and the aromas they are drawn to. It opens on
/// the 주종 of the newest record.
class MyTasteScreen extends StatefulWidget {
  const MyTasteScreen({
    required this.gateway,
    required this.nickname,
    required this.onStartRecord,
    this.startingRecord = false,
    this.revision = 0,
    super.key,
  });

  final MyTasteGateway gateway;
  final String nickname;

  /// 기록하기 on a 주종 without a record.
  final VoidCallback onStartRecord;

  /// 기록하기 was pressed and waits for the server; it takes no second tap.
  final bool startingRecord;

  /// Grows when the member's records change: the taste is read again, and
  /// the old one stays until the new arrives.
  final int revision;

  /// The 주종 in the order of the tabs.
  static const kinds = <DrinkType>[
    DrinkType.whisky,
    DrinkType.wine,
    DrinkType.sake,
    DrinkType.koreanTraditional,
  ];

  @override
  State<MyTasteScreen> createState() => _MyTasteScreenState();
}

class _MyTasteScreenState extends State<MyTasteScreen> {
  MyTaste? _taste;
  Object? _failure;

  /// The tab chosen; until one is, the newest record's 주종 shows.
  DrinkType? _chosen;

  /// Tells the answer of the last request from a slower one before it.
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant MyTasteScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) unawaited(_load());
  }

  Future<void> _load() async {
    final asked = ++_asked;
    try {
      final taste = await widget.gateway.load();
      if (!mounted || asked != _asked) return;
      setState(() {
        _taste = taste;
        _failure = null;
      });
    } catch (error) {
      if (!mounted || asked != _asked) return;
      setState(() => _failure = error);
    }
  }

  void _retry() {
    setState(() => _failure = null);
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final taste = _taste;
    if (taste == null) {
      return Center(
        child: switch (_failure) {
          final failure? => AppErrorView(
            title: MyTasteWords.loadFailed,
            error: failure,
            onRetry: _retry,
          ),
          null => const AppLoadingView(),
        },
      );
    }
    final kind =
        _chosen ??
        DrinkType.fromKey(taste.openingKind) ??
        MyTasteScreen.kinds.first;
    final byKind = <DrinkType, KindTaste>{
      for (final each in taste.kinds) ?DrinkType.fromKey(each.kind): each,
    };
    final own = byKind[kind];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TasteKindTabs(
          kinds: MyTasteScreen.kinds,
          recorded: byKind.keys.toSet(),
          selected: kind,
          onSelected: (kind) => setState(() => _chosen = kind),
        ),
        Expanded(
          child: switch (own?.taste) {
            final profile? => _TastePanel(
              key: ValueKey<DrinkType>(kind),
              kind: kind,
              taste: profile,
              nickname: widget.nickname,
              one: own!.records == 1,
              photoUrl: widget.gateway.photoUrl,
            ),
            null => _NoTaste(
              kind: kind,
              recorded: own != null,
              onStartRecord: widget.startingRecord
                  ? null
                  : widget.onStartRecord,
            ),
          },
        ),
      ],
    );
  }
}

/// The taste of one 주종. After [one] record there is no range yet, only the
/// step they liked.
class _TastePanel extends StatelessWidget {
  const _TastePanel({
    required this.kind,
    required this.taste,
    required this.nickname,
    required this.one,
    required this.photoUrl,
    super.key,
  });

  final DrinkType kind;
  final TasteProfile taste;
  final String nickname;
  final bool one;
  final String? Function(String? reference) photoUrl;

  @override
  Widget build(BuildContext context) => AppPageScrollView(
    topPadding: AppSpacing.lg,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.socialX),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TasteHero(
            kind: kind,
            taste: taste,
            eyebrow: MyTasteWords.eyebrow(nickname, kind, one: one),
            onOpenMoments: () => unawaited(
              showTasteMoments(
                context,
                kind: kind,
                moments: taste.moments,
                photoUrl: photoUrl,
              ),
            ),
          ),
          if (taste.gauges.isNotEmpty) ...<Widget>[
            if (one)
              const Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.xxs,
                  AppSpacing.md,
                  AppSpacing.xxs,
                  0,
                ),
                child: KeptText(
                  MyTasteWords.oneRecordHint,
                  style: AppTextStyles.tasteLine,
                ),
              ),
            const SizedBox(height: AppSpacing.md),
            TasteGaugeCard(headline: taste.headline, gauges: taste.gauges),
          ],
          if (taste.aromas.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            TasteAromaCard(
              title: one ? MyTasteWords.aromasOfOne : MyTasteWords.aromas,
              aromas: taste.aromas,
            ),
          ],
        ],
      ),
    ),
  );
}

/// A 주종 nothing can be said of yet, and the way to its first record.
class _NoTaste extends StatelessWidget {
  const _NoTaste({
    required this.kind,
    required this.recorded,
    required this.onStartRecord,
  });

  final DrinkType kind;

  /// There are records, but none of a bottle taken well.
  final bool recorded;
  final VoidCallback? onStartRecord;

  static const _gyeolHeight = 92.0;

  @override
  Widget build(BuildContext context) => Align(
    // A little over the middle, where the eye rests.
    alignment: const Alignment(0, -.3),
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(
        horizontal: AppLayout.contentHorizontalPadding,
        vertical: AppSpacing.xxl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Image.asset(
            'assets/mascot/gyeol_sit.webp',
            height: _gyeolHeight,
            excludeFromSemantics: true,
          ),
          const SizedBox(height: AppSpacing.lg),
          KeptText(
            recorded
                ? MyTasteWords.notYetTitle(kind)
                : MyTasteWords.unknownTitle(kind),
            textAlign: TextAlign.center,
            style: AppTextStyles.tasteHeading,
          ),
          const SizedBox(height: AppSpacing.sm),
          KeptText(
            recorded
                ? MyTasteWords.notYetBody(kind)
                : MyTasteWords.unknownBody(kind),
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyMuted,
          ),
          const SizedBox(height: AppSpacing.xl),
          AppChip(
            key: const ValueKey<String>('my-taste-record'),
            label: MyTasteWords.record,
            variant: AppChipVariant.filled,
            leading: const AppColourIcon(AppColourIconAsset.pencil, size: 18),
            onPressed: onStartRecord,
          ),
        ],
      ),
    ),
  );
}
