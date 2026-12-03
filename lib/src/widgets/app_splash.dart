import 'package:flutter/material.dart';

/// The app icon's waves in the middle of the page as the app opens. With
/// [animate] they fade in, rising a little; without it they stand as they
/// end, for the screen that follows the animated one.
class AppSplash extends StatefulWidget {
  const AppSplash({this.animate = true, super.key});

  static const markAsset = 'assets/brand/soolgyul_waves.png';

  /// The animation and a moment to see it: the least the opening screen
  /// stays.
  static const shown = Duration(milliseconds: 1000);

  final bool animate;

  @override
  State<AppSplash> createState() => _AppSplashState();
}

class _AppSplashState extends State<AppSplash>
    with SingleTickerProviderStateMixin {
  static const _rise = 10.0;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
    value: widget.animate ? 0 : 1,
  );

  late final Animation<double> _progress = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    key: const ValueKey<String>('app-splash'),
    child: AnimatedBuilder(
      animation: _progress,
      builder: (context, child) => Opacity(
        opacity: _progress.value,
        child: Transform.translate(
          offset: Offset(0, _rise * (1 - _progress.value)),
          child: child,
        ),
      ),
      child: Image.asset(
        AppSplash.markAsset,
        width: 96,
        filterQuality: FilterQuality.medium,
        semanticLabel: '술결',
      ),
    ),
  );
}
