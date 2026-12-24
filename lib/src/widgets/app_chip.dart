import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design/app_tokens.dart';
import '../design/app_typography.dart';
import 'app_icon.dart';
import 'app_press_scale.dart';
import 'text_width.dart';

enum AppChipVariant { flat, soft, outline, filled, card }

enum AppChipSize { compact, regular, filter }

/// [positive] and [negative] colour a selected chip as liked (light green)
/// or marked as a burden (a warm warning red); unselected they look like
/// [brand]. [espresso] is the home's deep brown ink for its 기록하기 button.
enum AppChipTone { brand, espresso, olive, warm, neutral, positive, negative }

class AppChip extends StatelessWidget {
  const AppChip({
    required this.label,
    super.key,
    this.variant = AppChipVariant.soft,
    this.size = AppChipSize.regular,
    this.tone = AppChipTone.brand,
    this.selected = false,
    this.onPressed,
    this.leading,
    this.leadingIcon,
    this.trailingIcon,
    this.expand = false,
    this.inkLabel = false,
  });

  final String label;
  final AppChipVariant variant;
  final AppChipSize size;
  final AppChipTone tone;
  final bool selected;
  final VoidCallback? onPressed;

  /// A picture of the chip's own before its name, drawn as it is: the chip
  /// does not colour or size it. A picture has a margin of its own, so the
  /// chip's ends come a little closer and the name stands close to it.
  final Widget? leading;
  final AppIconAsset? leadingIcon;
  final AppIconAsset? trailingIcon;

  /// Fill the width given, with the name centred, for chips laid out as
  /// equal columns.
  final bool expand;

  /// Writes the name in the text's own dark whatever the tone, picked or
  /// not, so that only the chip's fill and edge say it is picked: for the
  /// answers of a question. A chip that would be filled dark when picked is
  /// filled with a pale tint of its colour and edged in it instead, so the
  /// dark name still reads.
  final bool inkLabel;

  /// How wide a chip named [label] stands, for a row that must know before
  /// it is laid out how many fit.
  static double widthOf(
    BuildContext context,
    String label, {
    AppChipSize size = AppChipSize.regular,
    bool trailingIcon = false,
  }) {
    final dimensions = _ChipDimensions.fromSize(size);
    final name = textWidthOf(
      context,
      label,
      AppTextStyles.labelSmall.copyWith(
        fontSize: dimensions.fontSize,
        fontWeight: dimensions.fontWeight,
      ),
    );
    return math.max(
      AppSizes.minimumTapTarget,
      name +
          (dimensions.horizontalPadding + dimensions.borderWidth) * 2 +
          (trailingIcon ? dimensions.iconGap + dimensions.iconSize : 0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dimensions = _ChipDimensions.fromSize(size);
    final resolved = _ChipColors.resolve(
      variant: variant,
      tone: tone,
      selected: selected,
    );
    final colors = inkLabel ? resolved.inked : resolved;
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.labelSmall.copyWith(
        fontSize: dimensions.fontSize,
        color: colors.foreground,
        fontWeight: dimensions.fontWeight,
      ),
    );
    Widget icon(AppIconAsset asset) =>
        AppIcon(asset, size: dimensions.iconSize, color: colors.foreground);

    final decoration = BoxDecoration(
      color: colors.background,
      borderRadius: BorderRadius.circular(dimensions.radius),
      border: switch (colors.border) {
        null => null,
        // A plain edge on a question's chip stands out from the page.
        AppColors.borderSubtle when size == AppChipSize.filter => Border.all(
          color: AppColors.borderStrong,
          width: dimensions.borderWidth,
        ),
        final border => Border.all(
          color: border,
          width: dimensions.borderWidth,
        ),
      },
    );
    final inner = Container(
      constraints: BoxConstraints(minHeight: dimensions.height),
      // An equal column is as wide as its row allows, so the name only needs
      // a small inset to keep clear of the rounded ends.
      padding: EdgeInsets.symmetric(
        horizontal: expand
            ? AppSpacing.xs
            : dimensions.horizontalPadding - (leading == null ? 0 : 2),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          if (leading != null) ...<Widget>[
            leading!,
            const SizedBox(width: AppSpacing.xs),
          ],
          if (leadingIcon != null) ...<Widget>[
            icon(leadingIcon!),
            SizedBox(width: dimensions.iconGap),
          ],
          // A chip given less room than its name shortens the name.
          Flexible(child: text),
          if (trailingIcon != null) ...<Widget>[
            SizedBox(width: dimensions.iconGap),
            icon(trailingIcon!),
          ],
        ],
      ),
    );

    if (onPressed == null) {
      return DecoratedBox(decoration: decoration, child: inner);
    }

    // The pressed look stays inside the chip, as on 피드's hashtags; the
    // rest of the tap target around a small chip takes the tap without it.
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: AppSizes.minimumTapTarget,
            minHeight: AppSizes.minimumTapTarget,
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: AppPressScale(
              builder: (context, onPressedChanged) => Material(
                type: MaterialType.transparency,
                borderRadius: BorderRadius.circular(dimensions.radius),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onPressed,
                  onHighlightChanged: onPressedChanged,
                  child: Ink(decoration: decoration, child: inner),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChipDimensions {
  const _ChipDimensions({
    required this.height,
    this.borderWidth = 1,
    required this.horizontalPadding,
    required this.radius,
    required this.fontSize,
    required this.iconSize,
    required this.iconGap,
    required this.fontWeight,
  });

  final double height;

  /// How thick the edge is drawn.
  final double borderWidth;
  final double horizontalPadding;
  final double radius;
  final double fontSize;
  final double iconSize;
  final double iconGap;
  final FontWeight fontWeight;

  factory _ChipDimensions.fromSize(AppChipSize size) {
    return switch (size) {
      AppChipSize.compact => const _ChipDimensions(
        height: 28,
        horizontalPadding: 10,
        radius: 14,
        fontSize: 12,
        iconSize: 14,
        iconGap: 6,
        fontWeight: FontWeight.w700,
      ),
      AppChipSize.regular => const _ChipDimensions(
        height: 34,
        horizontalPadding: 12,
        radius: 17,
        fontSize: 12,
        iconSize: 15,
        iconGap: 7,
        fontWeight: FontWeight.w800,
      ),
      // The questions' chips: a little taller, edged a little stronger.
      AppChipSize.filter => const _ChipDimensions(
        height: 42,
        horizontalPadding: 14,
        radius: 21,
        borderWidth: 1.5,
        fontSize: 13,
        iconSize: 16,
        iconGap: 6,
        fontWeight: FontWeight.w800,
      ),
    };
  }
}

class _ChipColors {
  const _ChipColors({
    required this.background,
    required this.foreground,
    required this.border,
  });

  final Color background;
  final Color foreground;
  final Color? border;

  /// The same fill and edge under a name in the text's own dark; a dark
  /// fill turns to a pale tint of itself, edged in its full colour.
  _ChipColors get inked => _ChipColors(
    background: foreground == AppColors.textOnPrimary
        ? background.withValues(alpha: 0.07)
        : background,
    foreground: AppColors.textPrimary,
    border: border,
  );

  factory _ChipColors.resolve({
    required AppChipVariant variant,
    required AppChipTone tone,
    required bool selected,
  }) {
    if (selected && tone == AppChipTone.positive) {
      return const _ChipColors(
        background: Color(0xFFE9EEDB),
        foreground: Color(0xFF44532C),
        border: Color(0xFFC3CDA4),
      );
    }
    if (selected && tone == AppChipTone.negative) {
      return const _ChipColors(
        background: Color(0xFFF5E3DE),
        foreground: Color(0xFF8A3326),
        border: Color(0xFFDDB0A6),
      );
    }
    final accent = switch (tone) {
      AppChipTone.brand ||
      AppChipTone.positive ||
      AppChipTone.negative => AppColors.actionPrimary,
      AppChipTone.espresso => AppColors.espresso,
      AppChipTone.olive => const Color(0xFF5F6A42),
      AppChipTone.warm => const Color(0xFF6A4931),
      AppChipTone.neutral => AppColors.textSecondary,
    };
    final strongAccent = switch (tone) {
      AppChipTone.brand ||
      AppChipTone.positive ||
      AppChipTone.negative => AppColors.actionPrimaryStrong,
      AppChipTone.espresso => AppColors.espresso,
      AppChipTone.olive => const Color(0xFF4A5530),
      AppChipTone.warm => const Color(0xFF5D3D28),
      AppChipTone.neutral => AppColors.textPrimary,
    };

    if (selected) {
      return _ChipColors(
        background: accent,
        foreground: AppColors.textOnPrimary,
        border: accent,
      );
    }

    return switch (variant) {
      AppChipVariant.flat => _ChipColors(
        background: tone == AppChipTone.olive
            ? const Color(0xFFEFEFE3)
            : tone == AppChipTone.warm
            ? const Color(0xFFF5EEE7)
            : AppColors.surfaceSoft,
        foreground: strongAccent,
        border: null,
      ),
      AppChipVariant.soft => _ChipColors(
        background: AppColors.surfaceSoft,
        foreground: strongAccent,
        border: AppColors.borderSubtle,
      ),
      AppChipVariant.outline => _ChipColors(
        background: Colors.transparent,
        foreground: strongAccent,
        border: AppColors.borderSubtle,
      ),
      AppChipVariant.card => _ChipColors(
        background: AppColors.surfaceCard,
        foreground: strongAccent,
        border: AppColors.borderSubtle,
      ),
      AppChipVariant.filled => _ChipColors(
        background: accent,
        foreground: AppColors.textOnPrimary,
        border: accent,
      ),
    };
  }
}
