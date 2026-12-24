import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/app_tokens.dart';
import '../design/app_typography.dart';
import '../design/start_flow_tokens.dart';
import 'kept_text.dart';

/// 결이 looking through a magnifier inside a turning ring, over what the
/// app is busy with: a card being made, photos being read, drinks being ranked.
class GyeolLooking extends StatefulWidget {
  const GyeolLooking({required this.message, this.note, super.key});

  final String message;

  /// A quieter line under [message].
  final String? note;

  @override
  State<GyeolLooking> createState() => _GyeolLookingState();
}

class _GyeolLookingState extends State<GyeolLooking>
    with SingleTickerProviderStateMixin {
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

  static const _size = 128.0;
  static const _faceWidth = 76.0;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox.square(
          dimension: _size,
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _RingPainter(_turn)),
                ),
              ),
              Positioned(
                left: (_size - _faceWidth) / 2,
                top: 34,
                width: _faceWidth,
                child: CustomPaint(
                  foregroundPainter: const _MagnifierPainter(),
                  child: Image.asset(
                    'assets/mascot/gyeol_face.webp',
                    width: _faceWidth,
                    filterQuality: FilterQuality.medium,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
        KeptText(
          widget.message,
          textAlign: TextAlign.center,
          style: StartFlow.waiting,
        ),
        if (widget.note case final note?) ...<Widget>[
          const SizedBox(height: AppSpacing.s10),
          KeptText(
            note,
            textAlign: TextAlign.center,
            style: AppTextStyles.sheetBody,
          ),
        ],
      ],
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.turn) : super(repaint: turn);

  final Animation<double> turn;

  @override
  void paint(Canvas canvas, Size size) {
    const width = 6.0;
    final ring = (Offset.zero & size).deflate(width);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawOval(ring, stroke..color = const Color(0xFFF0E2D0))
      ..drawArc(
        ring,
        (turn.value * 2 - .5) * math.pi,
        math.pi * .44,
        false,
        stroke..color = AppColors.actionPrimary,
      );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) => oldDelegate.turn != turn;
}

/// The magnifier over 결이's right cheek, in the face picture's own
/// 420 wide drawing.
class _MagnifierPainter extends CustomPainter {
  const _MagnifierPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 420);
    const middle = Offset(297, 150);
    const wood = Color(0xFF4A2C1E);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(
        const Offset(340, 196),
        const Offset(392, 262),
        stroke
          ..color = wood
          ..strokeWidth = 26,
      )
      ..drawCircle(middle, 62, Paint()..color = const Color(0xFFC99A72))
      ..drawPath(
        Path()
          ..moveTo(256, 128)
          ..arcToPoint(
            const Offset(281, 105),
            radius: const Radius.circular(46),
          ),
        stroke
          ..color = const Color(0xBFFFFFFF)
          ..strokeWidth = 7,
      )
      ..drawCircle(
        middle,
        62,
        stroke
          ..color = wood
          ..strokeWidth = 15,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_MagnifierPainter oldDelegate) => false;
}
