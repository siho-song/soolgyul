import 'package:flutter/material.dart';

import '../design/start_flow_tokens.dart';

/// The envelope the 한잔 카드 comes in.
class LetterEnvelope extends StatelessWidget {
  const LetterEnvelope({super.key});

  @override
  Widget build(BuildContext context) =>
      const CustomPaint(size: Size(58, 51), painter: _EnvelopePainter());
}

/// A letter standing out of its envelope, sealed with wax, drawn on 64×56.
class _EnvelopePainter extends CustomPainter {
  const _EnvelopePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 64);
    final fill = Paint();
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final letter = RRect.fromRectAndRadius(
      const Rect.fromLTWH(12, 3, 40, 36),
      const Radius.circular(5),
    );
    canvas
      ..drawRRect(letter, fill..color = StartFlow.letterPaper)
      ..drawRRect(
        letter,
        line
          ..color = StartFlow.letterPaperEdge
          ..strokeWidth = 1.5,
      );
    line
      ..color = StartFlow.letterLine
      ..strokeWidth = 3;
    for (final (y, width) in const <(double, double)>[
      (12, 15),
      (19, 26),
      (26, 20),
    ]) {
      canvas.drawLine(Offset(19, y), Offset(19 + width, y), line);
    }
    canvas
      ..drawPath(
        Path()
          ..moveTo(4, 22)
          ..lineTo(32, 40)
          ..lineTo(60, 22)
          ..lineTo(60, 47)
          ..arcToPoint(const Offset(54, 53), radius: const Radius.circular(6))
          ..lineTo(10, 53)
          ..arcToPoint(const Offset(4, 47), radius: const Radius.circular(6))
          ..close(),
        fill..color = StartFlow.letterEnvelope,
      )
      ..drawPath(
        Path()
          ..moveTo(5, 51)
          ..lineTo(26, 36)
          ..moveTo(59, 51)
          ..lineTo(38, 36),
        line
          ..color = StartFlow.letterFold
          ..strokeWidth = 2,
      )
      ..drawCircle(
        const Offset(32, 41),
        6.5,
        fill..color = StartFlow.letterSeal,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_EnvelopePainter oldDelegate) => false;
}
