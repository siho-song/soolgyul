import 'dart:ui' show ImageFilter;

import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Whether iOS 26 and later draws buttons with the system's Liquid Glass.
/// Tests and the screen-capture harness set it false so the Flutter-drawn
/// glass is used on any platform (a platform view does not render there).
bool appNativeGlass = true;

/// True when the system's own Liquid Glass is used for [AppGlass].
bool get appUsesNativeGlass =>
    appNativeGlass &&
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.iOS &&
    PlatformVersion.isIOS26OrLater;

/// A glass surface behind [child], for buttons and menus.
///
/// On iOS 26 and later it is the system's Liquid Glass, a native view laid
/// behind [child] that lets every touch through. Elsewhere it is drawn by
/// Flutter: a blur of what is behind, a translucent fill, a soft highlight
/// at the top and a thin light edge. [tint] colours the glass (a brown
/// button); null leaves it clear. The surface takes [child]'s size.
class AppGlass extends StatelessWidget {
  const AppGlass({
    required this.child,
    super.key,
    this.radius = 12,
    this.circle = false,
    this.tint,
    this.border,
    this.shadow,
    this.drawn = false,
  });

  final Widget child;
  final double radius;
  final bool circle;

  /// The glass's colour; its alpha is how much of the colour shows. Null is
  /// clear glass.
  final Color? tint;

  /// A line round the edge in place of the light one.
  final Color? border;

  final List<BoxShadow>? shadow;

  /// Always drawn by Flutter, never the system glass.
  final bool drawn;

  static const _blur = 14.0;
  static const _clearFill = Color(0x57FFFFFF);
  static const _edge = Color(0xA6FFFFFF);
  static const _highlightTop = Color(0x59FFFFFF);

  @override
  Widget build(BuildContext context) {
    if (!drawn && appUsesNativeGlass) {
      return LiquidGlassContainer(
        config: LiquidGlassConfig(
          shape: circle ? CNGlassEffectShape.circle : CNGlassEffectShape.rect,
          cornerRadius: circle ? null : radius,
          tint: tint,
        ),
        child: _edged(child),
      );
    }
    final borderRadius = circle ? null : BorderRadius.circular(radius);
    final shape = circle ? BoxShape.circle : BoxShape.rectangle;
    final ShapeBorder clip = circle
        ? const CircleBorder()
        : RoundedRectangleBorder(borderRadius: borderRadius!);
    final glass = ClipPath(
      clipper: ShapeBorderClipper(shape: clip),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: _blur, sigmaY: _blur),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: shape,
            borderRadius: borderRadius,
            color: tint ?? _clearFill,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: shape,
              borderRadius: borderRadius,
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.center,
                colors: <Color>[_highlightTop, Color(0x00FFFFFF)],
              ),
            ),
            position: DecorationPosition.background,
            child: _edged(child),
          ),
        ),
      ),
    );
    if (shadow == null) return glass;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: shape,
        borderRadius: borderRadius,
        boxShadow: shadow,
      ),
      child: glass,
    );
  }

  Widget _edged(Widget inner) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: BoxDecoration(
      shape: circle ? BoxShape.circle : BoxShape.rectangle,
      borderRadius: circle ? null : BorderRadius.circular(radius),
      border: Border.all(color: border ?? _edge),
    ),
    child: inner,
  );
}
