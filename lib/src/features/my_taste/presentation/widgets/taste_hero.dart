import 'package:flutter/material.dart';

import '../../../../core/catalog/drink_type.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/kept_text.dart';
import '../../data/my_taste_gateway.dart';
import '../../data/my_taste_words.dart';
import 'taste_kind_picture.dart';

/// The nickname on the 주종's colour with 결이 taking notes beside it, the
/// style the member is like under it, and the nickname before this one once
/// there was another.
class TasteHero extends StatelessWidget {
  const TasteHero({
    required this.kind,
    required this.taste,
    required this.eyebrow,
    required this.onOpenMoments,
    super.key,
  });

  final DrinkType kind;
  final TasteProfile taste;
  final String eyebrow;
  final VoidCallback onOpenMoments;

  static const _inset = AppSpacing.s6;
  static const _titleHeight = 136.0;
  static const _gyeolHeight = 112.0;

  @override
  Widget build(BuildContext context) => Material(
    color: kind.ground,
    borderRadius: BorderRadius.circular(AppRadii.pageCard),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.all(_inset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _titleHeight),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.lg,
                      AppSpacing.xs,
                      AppSpacing.xl,
                    ),
                    child: _Nickname(eyebrow: eyebrow, taste: taste),
                  ),
                ),
                // 결이 stands on the white strip under it.
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                  child: Image.asset(
                    'assets/mascot/gyeol_note.webp',
                    height: _gyeolHeight,
                    excludeFromSemantics: true,
                  ),
                ),
              ],
            ),
          ),
          _Lookalike(kind: kind, taste: taste),
          if (taste.moments.length > 1)
            _Before(
              nickname: taste.moments[1].nickname,
              onPressed: onOpenMoments,
            ),
        ],
      ),
    ),
  );
}

class _Nickname extends StatelessWidget {
  const _Nickname({required this.eyebrow, required this.taste});

  final String eyebrow;
  final TasteProfile taste;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      KeptText(
        eyebrow,
        style: AppTextStyles.tasteSmall.copyWith(
          color: AppColors.textSecondary,
        ),
      ),
      const SizedBox(height: AppSpacing.s6),
      Semantics(
        header: true,
        label: '${taste.words} ${taste.name}',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // Two lines whatever they hold: a long one is drawn smaller.
            for (final line in <String>[taste.words, taste.name])
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  line,
                  maxLines: 1,
                  style: AppTextStyles.tasteNickname,
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

class _Lookalike extends StatelessWidget {
  const _Lookalike({required this.kind, required this.taste});

  final DrinkType kind;
  final TasteProfile taste;

  static const _tile = Size(56, 70);
  static const _picture = 52.0;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.surfaceCard,
      borderRadius: BorderRadius.circular(AppRadii.card),
    ),
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.s14),
      child: Row(
        children: <Widget>[
          Container(
            width: _tile.width,
            height: _tile.height,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: kind.ground,
              borderRadius: BorderRadius.circular(AppRadii.listPhoto),
            ),
            child: TasteKindPicture(kind: kind, size: _picture),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  MyTasteWords.lookalike,
                  style: AppTextStyles.tasteSmall,
                ),
                KeptText(taste.lookalike, style: AppTextStyles.drinkListName),
                if (taste.lookalikeNote case final note?)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xxs),
                    child: KeptText(note, style: AppTextStyles.tasteLine),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// 전에는 순하고 달콤한 버번파였어요, which opens the moments it changed.
class _Before extends StatelessWidget {
  const _Before({required this.nickname, required this.onPressed});

  final String nickname;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      key: const ValueKey<String>('taste-moments-open'),
      onTap: onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.minimumTapTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s14),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      const TextSpan(text: MyTasteWords.before),
                      TextSpan(
                        text: nickname,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const TextSpan(text: MyTasteWords.beforeEnd),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.tasteLine,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              const Text(MyTasteWords.more, style: AppTextStyles.sectionAction),
              const AppIcon(
                AppIconAsset.next,
                size: AppSizes.iconXs,
                color: AppColors.actionPrimaryStrong,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
