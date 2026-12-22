import 'package:flutter/material.dart';

import '../design/app_tokens.dart';
import 'app_glass.dart';
import 'app_icon.dart';

/// How the button sits on what is behind it: `scrim` is a dark circle for
/// use over a photo or the camera, `floating` a light raised circle on a
/// photo's corner, `filled` a warm brown circle in the brand's colour.
enum AppIconButtonVariant { bare, outline, scrim, floating, filled }

enum AppIconButtonSize { mini, small, compact, medium }

/// [onAccent] is the white mark on a filled [AppIconButtonVariant.filled]
/// button, such as the home search bar's camera.
enum AppIconButtonTone { brand, accent, ink, neutral, onAccent }

class AppIconButton extends StatelessWidget {
  const AppIconButton({
    required this.onPressed,
    required this.tooltip,
    super.key,
    this.variant = AppIconButtonVariant.bare,
    this.size = AppIconButtonSize.medium,
    this.tone = AppIconButtonTone.brand,
    this.icon,
    this.child,
    this.glass = false,
  }) : assert(
         (icon == null) != (child == null),
         'give either an icon or a child',
       );

  /// One of the app's icons, drawn at the size's icon size in the tone.
  final AppIconAsset? icon;

  /// A mark the icon set does not have, drawn as given.
  final Widget? child;
  final VoidCallback? onPressed;
  final String tooltip;
  final AppIconButtonVariant variant;
  final AppIconButtonSize size;
  final AppIconButtonTone tone;

  /// A glass circle: only the buttons at the top of a screen, in or right
  /// under its header, are glass (user, 2026-12-21); every other button is
  /// drawn plain.
  final bool glass;

  @override
  Widget build(BuildContext context) {
    final metrics = _IconButtonMetrics.fromSize(size);
    final colors = _IconButtonColors.resolve(variant: variant, tone: tone);
    final shadow = variant == AppIconButtonVariant.floating
        ? AppShadows.floatingControl
        : null;
    final button = IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        fixedSize: Size.square(metrics.buttonSize),
        minimumSize: Size.square(metrics.buttonSize),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: colors.foreground,
        backgroundColor: glass ? null : colors.background,
        shape: const CircleBorder(),
      ),
      icon:
          child ??
          AppIcon(icon!, size: metrics.iconSize, color: colors.foreground),
    );

    if (!glass) {
      return Container(
        width: metrics.buttonSize,
        height: metrics.buttonSize,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: colors.border == null
              ? null
              : Border.all(color: colors.border!),
          boxShadow: shadow,
        ),
        child: button,
      );
    }
    return SizedBox.square(
      dimension: metrics.buttonSize,
      child: AppGlass(
        circle: true,
        tint: colors.glassTint,
        border: colors.border,
        shadow: shadow,
        child: button,
      ),
    );
  }
}

class _IconButtonMetrics {
  const _IconButtonMetrics({required this.buttonSize, required this.iconSize});

  factory _IconButtonMetrics.fromSize(AppIconButtonSize size) {
    return switch (size) {
      AppIconButtonSize.mini => const _IconButtonMetrics(
        buttonSize: 28,
        iconSize: AppSizes.iconXs,
      ),
      AppIconButtonSize.small => const _IconButtonMetrics(
        buttonSize: 32,
        iconSize: AppSizes.iconSm,
      ),
      AppIconButtonSize.compact => const _IconButtonMetrics(
        buttonSize: AppSizes.minimumTapTarget,
        iconSize: 20,
      ),
      AppIconButtonSize.medium => const _IconButtonMetrics(
        buttonSize: AppSizes.headerButton,
        iconSize: AppSizes.headerIcon,
      ),
    };
  }

  final double buttonSize;
  final double iconSize;
}

class _IconButtonColors {
  const _IconButtonColors({
    required this.foreground,
    required this.background,
    this.border,
  });

  factory _IconButtonColors.resolve({
    required AppIconButtonVariant variant,
    required AppIconButtonTone tone,
  }) {
    final foreground = switch (tone) {
      AppIconButtonTone.brand => AppColors.actionPrimaryStrong,
      AppIconButtonTone.accent => AppColors.actionPrimary,
      AppIconButtonTone.ink => AppColors.textPrimary,
      AppIconButtonTone.neutral => AppColors.textTertiary,
      AppIconButtonTone.onAccent => AppColors.textOnPrimary,
    };

    return switch (variant) {
      AppIconButtonVariant.bare => _IconButtonColors(
        foreground: foreground,
        background: Colors.transparent,
      ),
      AppIconButtonVariant.outline => _IconButtonColors(
        foreground: foreground,
        background: Colors.transparent,
        border: AppColors.borderSubtle,
      ),
      AppIconButtonVariant.scrim => _IconButtonColors(
        foreground: foreground,
        background: Colors.black38,
      ),
      AppIconButtonVariant.floating => _IconButtonColors(
        foreground: foreground,
        background: AppColors.surfaceCanvas.withValues(alpha: .92),
        border: AppColors.borderSubtle,
      ),
      AppIconButtonVariant.filled => _IconButtonColors(
        foreground: foreground,
        background: AppColors.actionPrimary,
      ),
    };
  }

  final Color foreground;
  final Color background;
  final Color? border;

  /// Clear glass unless the variant has a colour of its own.
  Color? get glassTint => background == Colors.transparent ? null : background;
}
