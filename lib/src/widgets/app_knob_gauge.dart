import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';

import '../design/app_tokens.dart';
import '../design/app_typography.dart';

/// A five-step gauge with a round knob: the name at the upper left, the
/// chosen step's words at the upper right, a bar of five dots filled up to
/// the knob, and the words of the bar's two ends under it.
///
/// A tap near a dot chooses its step and a sideways drag moves the knob from
/// step to step. With no [onChoose] the gauge is only read.
///
/// ```dart
/// AppKnobGauge(
///   id: 'sweetness',
///   label: '단맛',
///   level: 3,                             // null: nothing chosen, no knob
///   ends: ('드라이', '스위트'),
///   wordAt: (level) => words[level - 1],  // optional
///   onChoose: (level) => …,               // null: read only
/// )
/// ```
class AppKnobGauge extends StatefulWidget {
  const AppKnobGauge({
    required this.id,
    required this.label,
    required this.level,
    this.ends,
    this.wordAt,
    this.onChoose,
    super.key,
  });

  static const steps = 5;

  /// Names the gauge's parts in their keys: `gauge:<id>:<step>` for a
  /// step's tap area, `gauge-name:<id>` and `gauge-word:<id>`.
  final String id;
  final String label;

  /// The step chosen, 1 to 5; null while none is.
  final int? level;

  /// The words under the bar's two ends.
  final (String low, String high)? ends;

  /// The words of a step, written at the upper right once it is chosen and
  /// read out as the gauge's value; null writes none.
  final String Function(int level)? wordAt;

  /// A tap on the current step clears it, a drag always picks a step.
  final ValueChanged<int?>? onChoose;

  @override
  State<AppKnobGauge> createState() => _AppKnobGaugeState();
}

class _AppKnobGaugeState extends State<AppKnobGauge> {
  static const _barHeight = 16.0;

  /// How far the first and the last dot stand from the bar's ends.
  static final _dotInset = _KnobSizes.touched.dotInset;
  static const _barTop = 7.0;
  static const _wordsTop = _barTop + _barHeight + AppSpacing.s6;

  static final _name = AppTextStyles.onboardingOptionLabel.copyWith(
    fontWeight: FontWeight.w700,
  );
  static final _word = AppTextStyles.labelSmall.copyWith(
    fontSize: 12.5,
    height: 18 / 12.5,
    fontWeight: FontWeight.w600,
    letterSpacing: -.3,
    color: AppColors.actionPrimary,
  );
  static final _end = AppTextStyles.labelSmall.copyWith(
    fontSize: 11.5,
    fontWeight: FontWeight.w500,
    color: AppQuestionColors.gaugeEnd,
  );

  /// The step the drag under way last chose, so each is handed over once.
  int? _dragged;

  /// Where the finger of the drag under way came down.
  Offset? _dragDown;

  /// Whether the drag under way moves the knob: null until the finger has
  /// moved far enough to tell, then true only for a sideways drag. On a
  /// page that does not scroll the drag is given even an up-and-down
  /// movement, which must leave the choice as it is.
  bool? _dragSideways;

  void _dragAt(Offset position, int Function(double x) stepAt) {
    final down = _dragDown;
    if (down == null) return;
    final moved = position - down;
    if (_dragSideways == null) {
      if (moved.distance < kTouchSlop) return;
      _dragSideways = moved.dx.abs() > moved.dy.abs();
    }
    if (!_dragSideways!) return;
    final step = stepAt(position.dx);
    if (step == _dragged) return;
    _dragged = step;
    widget.onChoose!(step);
  }

  Widget _ends() => switch (widget.ends) {
    (final low, final high) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(child: Text(low, style: _end)),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(high, textAlign: TextAlign.right, style: _end),
        ),
      ],
    ),
    null => const SizedBox.shrink(),
  };

  Widget _bar() => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final gap = (width - _dotInset * 2) / (AppKnobGauge.steps - 1);
      int stepAt(double x) =>
          ((x - _dotInset) / gap).round().clamp(0, AppKnobGauge.steps - 1) + 1;
      final face = ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.minimumTapTarget),
        child: Stack(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(top: _wordsTop),
              child: _ends(),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: _barTop,
              height: _barHeight,
              child: TweenAnimationBuilder<double>(
                // The knob slides to its step; it does not slide in from
                // the bar's start when the first step is chosen.
                key: ValueKey<bool>(widget.level == null),
                tween: Tween<double>(end: (widget.level ?? 0).toDouble()),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : AppDurations.standard,
                curve: Curves.easeOutCubic,
                builder: (context, at, _) => CustomPaint(
                  painter: _KnobBarPainter(
                    at: widget.level == null ? null : at,
                    sizes: _KnobSizes.touched,
                  ),
                ),
              ),
            ),
            if (widget.onChoose case final choose?)
              for (var step = 1; step <= AppKnobGauge.steps; step++)
                Positioned(
                  top: 0,
                  bottom: 0,
                  left: (_dotInset + (step - 1.5) * gap).clamp(0, width),
                  right: (width - _dotInset - (step - .5) * gap).clamp(
                    0,
                    width,
                  ),
                  child: GestureDetector(
                    key: ValueKey<String>('gauge:${widget.id}:$step'),
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: () => choose(step == widget.level ? null : step),
                  ),
                ),
          ],
        ),
      );
      if (widget.onChoose == null) return face;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        // Sideways only, so the page under it still scrolls up and down.
        onHorizontalDragDown: (details) {
          _dragDown = details.localPosition;
          _dragSideways = null;
          _dragged = widget.level;
        },
        onHorizontalDragStart: (details) =>
            _dragAt(details.localPosition, stepAt),
        onHorizontalDragUpdate: (details) =>
            _dragAt(details.localPosition, stepAt),
        child: face,
      );
    },
  );

  String _valueAt(int? level) => level == null
      ? '선택 안 함'
      : widget.wordAt?.call(level) ?? '$level / ${AppKnobGauge.steps}';

  @override
  Widget build(BuildContext context) {
    final level = widget.level;
    final choose = widget.onChoose;
    final canRaise = choose != null && level != AppKnobGauge.steps;
    final canLower = choose != null && level != null;
    final lower = level == null || level == 1 ? null : level - 1;
    final word = level == null ? null : widget.wordAt?.call(level);
    return Semantics(
      container: true,
      slider: true,
      readOnly: choose == null,
      label: widget.label,
      value: _valueAt(level),
      increasedValue: canRaise ? _valueAt((level ?? 0) + 1) : null,
      decreasedValue: canLower ? _valueAt(lower) : null,
      onIncrease: canRaise ? () => choose((level ?? 0) + 1) : null,
      onDecrease: canLower ? () => choose(lower) : null,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              Text(
                widget.label,
                key: ValueKey<String>('gauge-name:${widget.id}'),
                style: _name,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  word ?? '',
                  key: ValueKey<String>('gauge-word:${widget.id}'),
                  textAlign: TextAlign.right,
                  style: _word,
                ),
              ),
            ],
          ),
          _bar(),
        ],
      ),
    );
  }
}

/// How large a knob bar's parts are drawn: how far its first and last dot
/// stand from its ends, and the radius of a dot and of the knob.
enum _KnobSizes {
  touched(dotInset: 11, dot: 4, knob: 13, knobEdge: 3),
  read(dotInset: 7.5, dot: 2.5, knob: 9, knobEdge: 2.5);

  const _KnobSizes({
    required this.dotInset,
    required this.dot,
    required this.knob,
    required this.knobEdge,
  });

  final double dotInset;
  final double dot;
  final double knob;
  final double knobEdge;
}

/// The knob gauge's bar alone, smaller and only read: [level] of the five
/// steps, for a line that names it on its own.
class AppKnobBar extends StatelessWidget {
  const AppKnobBar({required this.level, super.key});

  final int level;

  static const _height = 11.0;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${AppKnobGauge.steps}단계 중 $level',
    child: SizedBox(
      height: _height,
      width: double.infinity,
      child: CustomPaint(
        painter: _KnobBarPainter(at: level.toDouble(), sizes: _KnobSizes.read),
      ),
    ),
  );
}

/// A read bar that shows a run of steps in place of one: a band over the
/// [liked] steps, or a knob where they are one step, and a red ring on each
/// step in [minded]. It says nothing by itself: what it shows is read out by
/// the line it stands on.
class AppRangeBar extends StatelessWidget {
  const AppRangeBar({
    required this.liked,
    this.minded = const <int>[],
    super.key,
  });

  final (int from, int to)? liked;
  final List<int> minded;

  static const _height = 11.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _height,
    width: double.infinity,
    child: CustomPaint(
      painter: _RangeBarPainter(liked: liked, minded: minded),
    ),
  );
}

class _RangeBarPainter extends CustomPainter {
  const _RangeBarPainter({required this.liked, required this.minded});

  final (int, int)? liked;
  final List<int> minded;

  /// How far the first and last dot stand from the bar's ends, which is how
  /// far the band runs past its first and last step.
  static const _inset = 9.0;
  static const _dot = 2.5;
  static const _bandOverTrack = 2.0;
  static const _knob = 9.5;
  static const _knobEdge = 3.0;
  static const _ring = 8.5;
  static const _ringEdge = 2.5;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    final gap = (size.width - _inset * 2) / (AppKnobGauge.steps - 1);
    double xOf(int step) => _inset + (step - 1) * gap;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(middle)),
      Paint()..color = AppQuestionColors.gaugeTrack,
    );
    final band = switch (liked) {
      (final from, final to) when from < to => (from, to),
      _ => null,
    };
    if (band case (final from, final to)) {
      final half = middle + _bandOverTrack;
      canvas.drawRRect(
        RRect.fromLTRBR(
          xOf(from) - _inset,
          middle - half,
          xOf(to) + _inset,
          middle + half,
          Radius.circular(half),
        ),
        Paint()..color = AppColors.actionPrimary,
      );
    }
    for (var step = 1; step <= AppKnobGauge.steps; step++) {
      final covered = band != null && step >= band.$1 && step <= band.$2;
      canvas.drawCircle(
        Offset(xOf(step), middle),
        _dot,
        Paint()
          ..color = covered
              ? AppQuestionColors.gaugeDotLiked
              : AppQuestionColors.gaugeDot,
      );
    }
    void mark(int step, double radius, double edge, Color line, Color fill) =>
        canvas
          ..drawCircle(Offset(xOf(step), middle), radius, Paint()..color = line)
          ..drawCircle(
            Offset(xOf(step), middle),
            radius - edge,
            Paint()..color = fill,
          );
    if (liked case (final from, final to) when from == to) {
      mark(
        from,
        _knob,
        _knobEdge,
        AppColors.actionPrimary,
        AppQuestionColors.gaugeKnob,
      );
    }
    for (final step in minded) {
      mark(
        step,
        _ring,
        _ringEdge,
        AppQuestionColors.gaugeMinded,
        AppQuestionColors.gaugeMindedFill,
      );
    }
  }

  @override
  bool shouldRepaint(_RangeBarPainter old) =>
      old.liked != liked || !listEquals(old.minded, minded);
}

/// The track, the fill up to the knob at step [at] (between steps while it
/// slides), the five dots and the knob; no fill and no knob while null.
class _KnobBarPainter extends CustomPainter {
  const _KnobBarPainter({required this.at, required this.sizes});

  final double? at;
  final _KnobSizes sizes;

  @override
  void paint(Canvas canvas, Size size) {
    final _KnobSizes(:dotInset, :dot, :knob, :knobEdge) = sizes;
    final middle = size.height / 2;
    final radius = Radius.circular(middle);
    final gap = (size.width - dotInset * 2) / (AppKnobGauge.steps - 1);
    final track = RRect.fromRectAndRadius(Offset.zero & size, radius);
    canvas.drawRRect(track, Paint()..color = AppQuestionColors.gaugeTrack);
    final knobX = at == null ? null : dotInset + (at! - 1) * gap;
    if (knobX != null) {
      canvas
        ..save()
        ..clipRRect(track)
        ..drawRect(
          Rect.fromLTRB(0, 0, knobX, size.height),
          Paint()..color = AppColors.actionPrimary,
        )
        ..restore();
    }
    for (var step = 0; step < AppKnobGauge.steps; step++) {
      final x = dotInset + step * gap;
      canvas.drawCircle(
        Offset(x, middle),
        dot,
        Paint()
          ..color = knobX != null && x < knobX
              ? AppQuestionColors.gaugeDotPassed
              : AppQuestionColors.gaugeDot,
      );
    }
    if (knobX == null) return;
    final centre = Offset(knobX, middle);
    canvas
      ..drawCircle(
        centre.translate(0, 1),
        knob,
        Paint()
          ..color = AppQuestionColors.gaugeKnobShadow
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      )
      ..drawCircle(centre, knob, Paint()..color = AppColors.actionPrimary)
      ..drawCircle(
        centre,
        knob - knobEdge,
        Paint()..color = AppQuestionColors.gaugeKnob,
      );
  }

  @override
  bool shouldRepaint(_KnobBarPainter old) => old.at != at || old.sizes != sizes;
}
