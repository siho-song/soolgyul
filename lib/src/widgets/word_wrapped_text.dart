import 'package:flutter/material.dart';

double _textWidth(
  String text,
  TextStyle style,
  TextDirection direction,
  TextScaler scaler,
) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: direction,
    textScaler: scaler,
    maxLines: 1,
  )..layout();
  final measured = painter.width;
  painter.dispose();
  return measured;
}

/// [text] filled line by line with whole words, each line within [maxWidth]
/// when set in [style]; a word wider than the line stays whole on its own.
List<String> wordWrapLines(
  String text,
  TextStyle style,
  double maxWidth, {
  required TextDirection direction,
  required TextScaler scaler,
}) {
  double width(String line) => _textWidth(line, style, direction, scaler);

  final lines = <String>[];
  var line = '';
  for (final word in text.trim().split(RegExp(r'\s+'))) {
    final next = line.isEmpty ? word : '$line $word';
    if (line.isEmpty || width(next) <= maxWidth) {
      line = next;
    } else {
      lines.add(line);
      line = word;
    }
  }
  lines.add(line);
  return lines;
}

/// A name that breaks between its words only: Korean text breaks after any
/// syllable by default, which splits a word (샹베르 / 탱). The lines are filled
/// by whole words, then written with a line break between them; a word wider
/// than the whole line is the one thing still broken inside. Past [maxLines]
/// the rest is cut with "…"; with a [cutMark] the last line is shortened to
/// end with it instead, and [onCutTap] then makes the text tappable.
class WordWrappedText extends StatelessWidget {
  const WordWrappedText(
    this.text, {
    required this.style,
    required this.maxLines,
    this.cutMark,
    this.onCutTap,
    super.key,
  });

  final String text;
  final TextStyle style;
  final int maxLines;
  final String? cutMark;
  final VoidCallback? onCutTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final direction = Directionality.of(context);
      final scaler = MediaQuery.textScalerOf(context);
      final merged = DefaultTextStyle.of(context).style.merge(style);
      final lines = wordWrapLines(
        text,
        merged,
        constraints.maxWidth,
        direction: direction,
        scaler: scaler,
      );
      final cut = lines.length > maxLines;
      final mark = cutMark;
      var shown = lines;
      if (cut) {
        // What does not fit in [maxLines] is the last line; with a [cutMark]
        // it is shortened until it carries the mark within the width.
        final rest = lines.skip(maxLines - 1).join(' ');
        var low = 0;
        var high = rest.length;
        while (mark != null && low < high) {
          final mid = (low + high + 1) ~/ 2;
          if (_textWidth(
                '${rest.substring(0, mid).trimRight()}$mark',
                merged,
                direction,
                scaler,
              ) <=
              constraints.maxWidth) {
            low = mid;
          } else {
            high = mid - 1;
          }
        }
        shown = <String>[
          ...lines.take(maxLines - 1),
          mark == null ? rest : '${rest.substring(0, low).trimRight()}$mark',
        ];
      }
      final body = Semantics(
        label: text,
        excludeSemantics: true,
        child: Text(
          shown.join('\n'),
          maxLines: maxLines,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      );
      return cut && onCutTap != null
          ? GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onCutTap,
              child: body,
            )
          : body;
    },
  );
}
