import 'package:flutter/widgets.dart';

/// The iPhone's swipe in from the left edge, for a page that goes back
/// within itself (a question to the one before) and so holds its own
/// swipe off: a drag from the edge far or fast enough goes back one step.
/// Disabled, the page is drawn as it is.
class EdgeSwipeBack extends StatefulWidget {
  const EdgeSwipeBack({
    required this.onBack,
    required this.child,
    this.enabled = true,
    super.key,
  });

  final VoidCallback onBack;
  final Widget child;
  final bool enabled;

  /// How far in from the edge a swipe may start: the iPhone's own.
  static const edgeWidth = 20.0;

  /// How far, or how fast, a drag must go to count as the swipe.
  static const distance = 80.0;
  static const speed = 700.0;

  @override
  State<EdgeSwipeBack> createState() => _EdgeSwipeBackState();
}

class _EdgeSwipeBackState extends State<EdgeSwipeBack> {
  double _dragged = 0;

  void _end(DragEndDetails details) {
    if (_dragged >= EdgeSwipeBack.distance ||
        (_dragged > 0 &&
            details.velocity.pixelsPerSecond.dx >= EdgeSwipeBack.speed)) {
      widget.onBack();
    }
    _dragged = 0;
  }

  @override
  Widget build(BuildContext context) => Stack(
    // The page is laid out as it would be without the edge.
    fit: StackFit.passthrough,
    children: <Widget>[
      widget.child,
      if (widget.enabled)
        PositionedDirectional(
          start: 0,
          top: 0,
          bottom: 0,
          width: EdgeSwipeBack.edgeWidth,
          child: GestureDetector(
            key: const ValueKey<String>('edge-swipe-back'),
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (_) => _dragged = 0,
            onHorizontalDragUpdate: (details) => _dragged += details.delta.dx,
            onHorizontalDragEnd: _end,
            onHorizontalDragCancel: () => _dragged = 0,
          ),
        ),
    ],
  );
}
