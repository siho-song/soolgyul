import 'package:flutter/material.dart';

import '../design/app_tokens.dart';
import 'app_press_scale.dart';

enum AppSurfaceVariant { flat, outlined }

class AppSurface extends StatelessWidget {
  const AppSurface({
    required this.child,
    super.key,
    this.variant = AppSurfaceVariant.flat,
    this.padding = EdgeInsets.zero,
    this.borderRadius = AppRadii.card,
    this.backgroundColor,
    this.height,
    this.width,
    this.borderColor,
    this.borderWidth = 1,
    this.boxShadow,
    this.backgroundImage,
    this.onPressed,
    this.semanticLabel,
  });

  final Widget child;
  final AppSurfaceVariant variant;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? backgroundColor;
  final double? height;
  final double? width;
  final Color? borderColor;
  final double borderWidth;
  final List<BoxShadow>? boxShadow;
  final DecorationImage? backgroundImage;
  final VoidCallback? onPressed;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final showBorder = variant == AppSurfaceVariant.outlined;
    final resolvedColor = backgroundColor ?? AppColors.surfacePrimary;
    final resolvedBorderColor = borderColor ?? AppColors.borderSubtle;

    final decoration = BoxDecoration(
      color: resolvedColor,
      borderRadius: BorderRadius.circular(borderRadius),
      border: showBorder
          ? Border.all(color: resolvedBorderColor, width: borderWidth)
          : null,
      boxShadow: boxShadow,
      image: backgroundImage,
    );

    if (onPressed == null) {
      return Container(
        width: width,
        height: height,
        padding: padding,
        decoration: decoration,
        child: child,
      );
    }

    return Semantics(
      button: true,
      label: semanticLabel,
      child: AppPressScale(
        builder: (context, onPressedChanged) => Container(
          width: width,
          height: height,
          decoration: decoration,
          clipBehavior: Clip.antiAlias,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onPressed,
              onHighlightChanged: onPressedChanged,
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// A part of a page that lies on the page's paper with no box of its own,
/// its text in line with the page's; the parts are parted by
/// [AppSectionRule]. A part that opens more is tapped as a whole.
class AppSection extends StatelessWidget {
  const AppSection({
    required this.child,
    super.key,
    this.onPressed,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => AppSurface(
    width: double.infinity,
    borderRadius: AppRadii.compactCard,
    backgroundColor: Colors.transparent,
    onPressed: onPressed,
    semanticLabel: semanticLabel,
    child: child,
  );
}

/// The thin line between two [AppSection]s, with room above and below it.
class AppSectionRule extends StatelessWidget {
  const AppSectionRule({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
    child: Divider(height: 1, thickness: 1, color: AppColors.borderSubtle),
  );
}
