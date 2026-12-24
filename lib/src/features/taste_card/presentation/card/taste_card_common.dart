part of '../taste_card_screen.dart';

// 술결 카드 여러 구역이 함께 쓰는 색, 글꼴, 작은 조각입니다.

abstract final class _TasteCardColors {
  static const canvas = Color(0xFFFCF9F6);
  static const wine = AppColors.actionPrimary;
  static const wineDeep = TasteCardGuideColors.wineDeep;
  static const ink = PaperInk.ink;
  static const inkSoft = PaperInk.inkSoft;

  /// The heart and the prohibit sign on the 핵심 요약 tags.
  static const tagRed = Color(0xFFD63B3B);

  static const ticketLine = TasteCardGuideColors.ticketLine;
}

/// A tag kind's icon is red for liked and burden, else ink; the 핵심 요약
/// tags and the heart of the 테이스팅 노트 are drawn the same way.
Color _tagIconColor(TasteCardTagKind kind) => switch (kind) {
  TasteCardTagKind.liked || TasteCardTagKind.burden => _TasteCardColors.tagRed,
  _ => _TasteCardColors.ink,
};

/// Card prose whose **marked** words (the engine's emphasis: the sensations
/// a paragraph is about, the verdict of its closing) are set bold. A marked
/// word the dictionary explains ([terms]) is also highlighted in [mark] and
/// opens its explanation in a balloon when touched; the text itself never
/// changes.
class _EmphasizedText extends StatelessWidget {
  const _EmphasizedText(
    this.text, {
    required this.style,
    this.terms = const <TasteCardTermViewData>[],
    this.mark = LetterCard.liked,
  });

  final String text;
  final TextStyle style;
  final List<TasteCardTermViewData> terms;
  final Color mark;

  @override
  Widget build(BuildContext context) {
    final strong = style.copyWith(fontWeight: FontWeight.w700);
    final parts = text.split('**');
    final spans = <InlineSpan>[];
    for (var i = 0; i < parts.length; i += 1) {
      if (parts[i].isEmpty) continue;
      final term = i.isOdd ? _termFor(parts[i]) : null;
      spans.add(
        term == null
            ? TextSpan(text: parts[i], style: i.isOdd ? strong : null)
            : WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: _TermWord(term: term, style: strong, mark: mark),
              ),
      );
    }
    return KeptText.rich(TextSpan(style: style, children: spans));
  }

  TasteCardTermViewData? _termFor(String word) {
    for (final term in terms) {
      if (term.word == word) return term;
    }
    return null;
  }
}

/// One explained word inside the prose, highlighted; a touch opens the
/// balloon right above it. The home's first tour ends on it.
class _TermWord extends StatelessWidget {
  const _TermWord({
    required this.term,
    required this.style,
    required this.mark,
  });

  final TasteCardTermViewData term;
  final TextStyle style;
  final Color mark;

  void _open(BuildContext context) => unawaited(
    showTermTooltip(
      context,
      title: term.label,
      kind: term.kind,
      text: term.description,
      headerAction: saveTermAction(context, term.key),
    ),
  );

  @override
  Widget build(BuildContext context) => Builder(
    builder: (context) => TourSpot(
      step: HomeTourStep.term,
      onTap: () => _open(context),
      child: GestureDetector(
        key: ValueKey<String>('taste-card-term-${term.word}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(context),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                mark.withValues(alpha: 0),
                mark.withValues(alpha: 0),
                mark,
                mark,
                mark.withValues(alpha: 0),
              ],
              stops: const <double>[
                0,
                LetterCard.markFrom,
                LetterCard.markFrom,
                LetterCard.markTo,
                LetterCard.markTo,
              ],
            ),
          ),
          child: Text(term.word, style: style),
        ),
      ),
    ),
  );
}

abstract final class _TasteCardText {
  static const headline = AppTextStyle(
    fontSize: 23,
    height: 1.58,
    fontWeight: FontWeight.w600,
    color: _TasteCardColors.ink,
  );

  static const body = AppTextStyle(
    fontSize: 14.5,
    height: 1.9,
    fontWeight: FontWeight.w400,
    color: _TasteCardColors.inkSoft,
  );
}
