part of '../taste_card_screen.dart';

// 좋았던 맛의 정체 / 아쉬웠던 맛의 정체 / 편안하게 다가왔던 이유: the parts of
// the letter, a dashed fold over each.

/// One part of the letter: its key, small label, paragraphs and the colour
/// its explained words are highlighted in.
typedef _Reasons = ({
  String key,
  String label,
  Color mark,
  List<TasteCardParagraphViewData> paragraphs,
});

class _LetterPart extends StatelessWidget {
  const _LetterPart({required this.reasons, required this.first});

  final _Reasons reasons;
  final bool first;

  /// The mark the server opens each point of a paragraph with.
  static const _point = '• ';

  @override
  Widget build(BuildContext context) => Column(
    key: ValueKey<String>('taste-card-${reasons.key}'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      if (!first) const SizedBox(height: AppSpacing.xxl),
      const _Fold(),
      const SizedBox(height: AppSpacing.lg),
      Text(reasons.label, style: LetterCard.label),
      KeptText(
        <String>[
          for (final paragraph in reasons.paragraphs) paragraph.answer,
        ].join(', '),
        style: LetterCard.heading,
      ),
      const SizedBox(height: AppSpacing.sm),
      for (final (index, (line, terms)) in _lines.indexed) ...<Widget>[
        if (index > 0) const SizedBox(height: AppSpacing.s10),
        if (line.startsWith(_point))
          _LetterPoint(
            text: line.substring(_point.length),
            terms: terms,
            mark: reasons.mark,
          )
        else
          _EmphasizedText(
            line,
            style: LetterCard.body,
            terms: terms,
            mark: reasons.mark,
          ),
      ],
    ],
  );

  /// Every point of every paragraph as a line of its own. A card written
  /// before the list form has no marks, and is drawn as prose.
  List<(String, List<TasteCardTermViewData>)> get _lines =>
      <(String, List<TasteCardTermViewData>)>[
        for (final paragraph in reasons.paragraphs)
          for (final line in paragraph.text.split(RegExp(r'\n+')))
            if (line.trim() case final text when text.isNotEmpty)
              (text, paragraph.terms),
      ];
}

/// One point of a part: a dot, and its sentences hanging beside it.
class _LetterPoint extends StatelessWidget {
  const _LetterPoint({
    required this.text,
    required this.terms,
    required this.mark,
  });

  final String text;
  final List<TasteCardTermViewData> terms;
  final Color mark;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      const SizedBox(
        width: LetterCard.pointIndent,
        child: ExcludeSemantics(child: Text('•', style: LetterCard.point)),
      ),
      Expanded(
        child: _EmphasizedText(
          text,
          style: LetterCard.body,
          terms: terms,
          mark: mark,
        ),
      ),
    ],
  );
}

/// The dashed line the letter is folded along.
class _Fold extends StatelessWidget {
  const _Fold();

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: 1,
    width: double.infinity,
    child: CustomPaint(painter: _FoldPainter()),
  );
}

class _FoldPainter extends CustomPainter {
  const _FoldPainter();

  static const _dash = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = LetterCard.fold;
    for (var x = 0.0; x < size.width; x += _dash * 2) {
      canvas.drawRect(Rect.fromLTWH(x, 0, _dash, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_FoldPainter oldDelegate) => false;
}
