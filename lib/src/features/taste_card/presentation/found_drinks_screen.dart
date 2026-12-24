import 'package:flutter/material.dart';

import '../../../core/catalog/drink_type.dart';
import '../../../core/format/korean_particles.dart';
import '../../../design/app_tokens.dart';
import '../../../design/start_flow_tokens.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_press_scale.dart';
import '../../../widgets/gyeol_looking.dart';
import '../../../widgets/letter_envelope.dart';
import '../data/visitor_ranking.dart';
import 'widgets/found_drinks_parts.dart';

/// What the app says while a card is made and its ranking is read.
const makingCardLine = '입맛을 정리하고 있어요';

/// In the app, what a visitor's first record found: the three popular
/// bottles of each 주종 and price band that fit best, and under them the
/// 술결 카드 that has come, which [onOpenCard] opens.
class FoundDrinksScreen extends StatelessWidget {
  const FoundDrinksScreen({
    required this.ranking,
    required this.onOpenCard,
    super.key,
  });

  final VisitorRanking ranking;
  final VoidCallback onOpenCard;

  static const _places = 3;

  /// 와인을, 위스키를.
  static String object(DrinkType kind) =>
      '${kind.label}${endsOnConsonant(kind.label) ? '을' : '를'}';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ranking,
    builder: (context, _) {
      if (!ranking.settled) return const GyeolLooking(message: makingCardLine);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  FoundDrinksHeading(
                    title: '나한테 맞는 술을 찾았어요!',
                    line: ranking.guessing
                        ? '${object(ranking.kind)} 한 병 기록하면 더 정확해져요'
                        : '가격대별 인기 술을 내 입맛 순서로 골랐어요',
                  ),
                  _KindTabs(ranking: ranking),
                  if (ranking.bands.isNotEmpty) ...<Widget>[
                    const SizedBox(height: AppSpacing.xs),
                    FoundPriceBands(ranking: ranking),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.socialX,
                    ),
                    child: FoundDrinksCard(ranking: ranking, places: _places),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.socialX,
              AppSpacing.sm,
              AppSpacing.socialX,
              AppSpacing.xl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _CardHasCome(onPressed: onOpenCard),
                const SizedBox(height: AppSpacing.md),
                AppButton(
                  key: const ValueKey<String>('open-first-card'),
                  label: '내 술결 카드 열어 보기',
                  size: AppButtonSize.sheet,
                  onPressed: onOpenCard,
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

/// The four 주종 as words, the record's own first.
class _KindTabs extends StatelessWidget {
  const _KindTabs({required this.ranking});

  final VisitorRanking ranking;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenX),
    child: Row(
      children: <Widget>[
        for (final (index, kind) in ranking.kinds.indexed) ...<Widget>[
          if (index > 0) const SizedBox(width: AppSpacing.xl),
          Semantics(
            button: true,
            selected: kind == ranking.kind,
            child: GestureDetector(
              key: ValueKey<String>('found-kind:${kind.key}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => ranking.chooseKind(kind),
              child: SizedBox(
                height: AppSizes.minimumTapTarget,
                child: Center(
                  child: Text(
                    kind.label,
                    style: kind == ranking.kind
                        ? StartFlow.kindTab.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          )
                        : StartFlow.kindTab,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// The strip that says the 술결 카드 has come, with its envelope.
class _CardHasCome extends StatelessWidget {
  const _CardHasCome({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => AppPressScale(
    builder: (context, onPressedChanged) => Material(
      color: StartFlow.letterStrip,
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: InkWell(
        key: const ValueKey<String>('first-card-strip'),
        borderRadius: BorderRadius.circular(AppRadii.card),
        onTap: onPressed,
        onHighlightChanged: onPressedChanged,
        child: const Padding(
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.s14,
          ),
          child: Row(
            children: <Widget>[
              LetterEnvelope(),
              SizedBox(width: AppSpacing.s14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('술결 카드도 도착했어요', style: StartFlow.drinkName),
                    SizedBox(height: AppSpacing.xxs),
                    Text('내가 느낀 맛의 정체가 들어 있어요', style: StartFlow.drinkKind),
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
