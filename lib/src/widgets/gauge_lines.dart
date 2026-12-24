import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/app_tokens.dart';
import '../design/note_sheet_text.dart';
import 'kept_text.dart';
import 'text_width.dart';

/// One gauge that is only read: its name, the level on it, and the words of
/// its two ends.
typedef GaugeLine = ({String label, int level, (String, String)? ends});

/// Gauges that are only read, one a line: its name, the word of its low
/// end, the bar [barOf] draws, the word of its high end. The names and the
/// end words of all of them stand in columns, so the bars line up.
///
/// With [markEnd] the end word the level leans to is written darker.
class GaugeLines extends StatelessWidget {
  const GaugeLines({
    required this.lines,
    required this.barOf,
    this.lineHeight = 26,
    this.markEnd = false,
    super.key,
  });

  final List<GaugeLine> lines;
  final Widget Function(GaugeLine line) barOf;
  final double lineHeight;
  final bool markEnd;

  /// The least a gauge's name takes, and the most a word at an end does
  /// before it goes on a second line.
  static const _leastName = 34.0;
  static const _mostEnd = 62.0;

  static final _markedEnd = NoteSheetText.gaugeEnd.copyWith(
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  /// A line may break after a · as at a space (드라이·/미네랄).
  static String _breakable(String word) => word.replaceAll('·', '·\u200B');

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    double widest(Iterable<String> words, TextStyle style) => words.fold(
      0,
      (most, word) => math.max(most, textWidthOf(context, word, style)),
    );
    double end(Iterable<String> words) => math.min(
      widest(words, markEnd ? _markedEnd : NoteSheetText.gaugeEnd),
      scaler.scale(_mostEnd),
    );
    final name = math.max(
      scaler.scale(_leastName),
      widest(lines.map((line) => line.label), NoteSheetText.gauge),
    );
    final low = end(lines.map((line) => line.ends?.$1).nonNulls);
    final high = end(lines.map((line) => line.ends?.$2).nonNulls);
    Widget word(
      String? text,
      double width,
      TextAlign align, {
      required bool leaning,
    }) => SizedBox(
      width: width,
      child: text == null
          ? null
          : KeptText(
              _breakable(text),
              textAlign: align,
              style: markEnd && leaning ? _markedEnd : NoteSheetText.gaugeEnd,
            ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final line in lines)
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: scaler.scale(lineHeight)),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: name,
                  child: Text(line.label, style: NoteSheetText.gauge),
                ),
                const SizedBox(width: AppSpacing.sm),
                if (low > 0) ...<Widget>[
                  word(
                    line.ends?.$1,
                    low,
                    TextAlign.right,
                    leaning: line.level <= 2,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Expanded(child: barOf(line)),
                if (high > 0) ...<Widget>[
                  const SizedBox(width: AppSpacing.sm),
                  word(
                    line.ends?.$2,
                    high,
                    TextAlign.left,
                    leaning: line.level >= 4,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
