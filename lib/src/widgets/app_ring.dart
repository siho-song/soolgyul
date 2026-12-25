import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/app_tokens.dart';

/// The app's waiting mark: a brown arc going round a pale ring at one pace.
/// Every wait turns the same ring, from the small one inside a button to the
/// one around 결이.
class AppRing extends StatefulWidget {
  const AppRing({
    this.size = 34,
    this.width = 3.5,
    this.color = AppColors.actionPrimary,
    this.track = pale,
    this.semanticsLabel,
    super.key,
  });

  /// The ring inside a field, a row or a button, in the [color] of the words
  /// beside it.
  const AppRing.small({
    this.size = 20,
    this.width = 2.2,
    Color? color,
    this.semanticsLabel,
    super.key,
  }) : color = color ?? AppColors.actionPrimary,
       track = color == null ? pale : null;

  static const pale = Color(0xFFF0E2D0);

  final double size;
  final double width;
  final Color color;

  /// The ring under the arc; null for a faint one in the arc's [color].
  final Color? track;
  final String? semanticsLabel;

  @override
  State<AppRing> createState() => _AppRingState();
}

class _AppRingState extends State<AppRing> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _turn.stop();
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.semanticsLabel,
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: _RingPainter(
          _turn,
          width: widget.width,
          color: widget.color,
          track: widget.track ?? widget.color.withValues(alpha: .22),
        ),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(
    this.turn, {
    required this.width,
    required this.color,
    required this.track,
  }) : super(repaint: turn);

  final Animation<double> turn;
  final double width;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = (Offset.zero & size).deflate(width / 2);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawOval(ring, stroke..color = track)
      ..drawArc(
        ring,
        (turn.value * 2 - .5) * math.pi,
        math.pi * .44,
        false,
        stroke..color = color,
      );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.turn != turn ||
      old.width != width ||
      old.color != color ||
      old.track != track;
}
