import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_choice_popup.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_network_image.dart';
import '../../../../widgets/app_state_view.dart';

/// The parts 친구 is drawn with: white cards lifted a
/// little, sand faces for what is quieter, buttons 52 tall, and sheets that
/// sit on the bottom edge with a handle. Parts are told apart by the tone
/// of their faces, not by lines.

/// A white card with the faintest warm edge and lift; [color] other than
/// white makes a flat face with neither.
class SocialCard extends StatelessWidget {
  const SocialCard({
    required this.child,
    this.color = AppColors.surfacePrimary,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.onPressed,
    this.semanticLabel,
    super.key,
  });

  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onPressed;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final white = color == AppColors.surfacePrimary;
    final radius = BorderRadius.circular(AppRadii.socialCard);
    final decoration = BoxDecoration(
      color: color,
      borderRadius: radius,
      border: white ? Border.all(color: AppColors.socialCardEdge) : null,
      boxShadow: white ? AppShadows.socialCard : null,
    );
    final content = Padding(padding: padding, child: child);
    // A card that is not tapped draws its own face: ink would be painted on
    // the page's surface and stay behind when the card moves.
    if (onPressed == null) {
      return DecoratedBox(decoration: decoration, child: content);
    }
    final face = Ink(decoration: decoration, child: content);
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        child: InkWell(borderRadius: radius, onTap: onPressed, child: face),
      ),
    );
  }
}

enum SocialTone {
  /// The page's one main action: brown, white words.
  primary,

  /// A quieter action: sand, brown words.
  sand,

  /// Ending something: brick red, white words.
  danger,

  /// Words alone.
  text,
}

class SocialButton extends StatelessWidget {
  const SocialButton({
    required this.label,
    required this.onPressed,
    this.tone = SocialTone.primary,
    this.loading = false,
    this.enabled = true,
    this.slim = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final SocialTone tone;
  final bool loading;
  final bool enabled;

  /// 48 tall instead of 52.
  final bool slim;

  @override
  Widget build(BuildContext context) {
    final (face, ink) = switch (tone) {
      SocialTone.primary => (AppColors.actionPrimary, AppColors.textOnPrimary),
      SocialTone.sand => (AppColors.socialSand, AppColors.actionPrimaryStrong),
      SocialTone.danger => (AppColors.socialDanger, AppColors.textOnPrimary),
      SocialTone.text => (Colors.transparent, AppColors.textSecondary),
    };
    final on = enabled && !loading && onPressed != null;
    final radius = BorderRadius.circular(AppRadii.socialButton);
    return Semantics(
      button: true,
      enabled: on,
      child: Opacity(
        opacity: enabled || loading ? 1 : .4,
        child: Material(
          color: face,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: on ? onPressed : null,
            child: SizedBox(
              height: tone == SocialTone.text
                  ? AppSizes.minimumTapTarget
                  : slim
                  ? AppSizes.socialButtonSlim
                  : AppSizes.socialButton,
              child: Center(
                child: loading
                    ? SizedBox.square(
                        dimension: AppSizes.iconMd,
                        child: AppSmallSpinner(color: ink),
                      )
                    : Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.socialButton.copyWith(
                          color: ink,
                          fontWeight: tone == SocialTone.text
                              ? FontWeight.w600
                              : null,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A choice among a few: brown when chosen, sand otherwise.
class SocialChoiceChip extends StatelessWidget {
  const SocialChoiceChip({
    required this.label,
    required this.selected,
    required this.onPressed,
    this.dense = false,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  /// 32 tall: filters over a list, which should not push it down.
  final bool dense;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: selected ? AppColors.actionPrimary : AppColors.socialSand,
      borderRadius: BorderRadius.circular(AppRadii.chip),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.chip),
        onTap: onPressed,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: dense ? AppSpacing.md : AppSpacing.s14,
            vertical: dense ? AppSpacing.s6 : AppSpacing.sm,
          ),
          child: Text(
            label,
            style: AppTextStyles.body.copyWith(
              color: selected
                  ? AppColors.textOnPrimary
                  : AppColors.textSecondary,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    ),
  );
}

/// A section's name over its first card.
class SocialSectionLabel extends StatelessWidget {
  const SocialSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.s10),
    child: Text(text, style: AppTextStyles.sectionTitleSm),
  );
}

/// A person's initial on a round face of an earth tone, the same tone for
/// the same name.
class SocialAvatar extends StatelessWidget {
  const SocialAvatar(
    this.name, {
    this.size = AppSizes.socialAvatar,
    this.tone,
    this.photoUrl,
    super.key,
  });

  final String name;
  final double size;

  /// The person's own photo; the initial face shows without one or when it
  /// cannot be loaded.
  final String? photoUrl;

  /// Which earth tone, for a list whose people should each wear another
  /// (their place in it); by default one read from the name.
  final int? tone;

  @override
  Widget build(BuildContext context) {
    final tones = AppColors.socialAvatars;
    final tone =
        tones[(this.tone ?? name.runes.fold<int>(0, (sum, r) => sum + r)) %
            tones.length];
    final face = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: tone, shape: BoxShape.circle),
      child: Text(
        name.isEmpty ? '?' : String.fromCharCode(name.runes.first),
        style: size > AppSizes.socialAvatar
            ? AppTextStyles.profileName.copyWith(
                fontSize: size * AppSizes.avatarInitialRatio,
              )
            : AppTextStyles.itemTitle,
      ),
    );
    final url = photoUrl;
    if (url == null || url.isEmpty) return face;
    return ClipOval(
      child: Image(
        image: ResizeImage.resizeIfNeeded(
          (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
          null,
          networkImageProvider(url),
        ),
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => face,
      ),
    );
  }
}

/// Shows [builder]'s content as a sheet on the bottom edge: a handle, top
/// corners rounded, the same dimming under every sheet. A [tall] sheet
/// fills most of the screen.
Future<T?> showSocialSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool tall = false,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: AppColors.surfacePrimary,
  barrierColor: AppColors.socialScrim,
  elevation: 0,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(
      top: Radius.circular(AppRadii.socialSheet),
    ),
  ),
  builder: (context) {
    final frame = _SheetFrame(tall: tall, child: builder(context));
    return tall ? FractionallySizedBox(heightFactor: .9, child: frame) : frame;
  },
);

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.child, required this.tall});

  final Widget child;
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final body = Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.sheetX,
        0,
        AppSpacing.sheetX,
        bottom + AppSpacing.xl + keyboard,
      ),
      child: child,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(
            top: AppSpacing.s10,
            bottom: AppSpacing.lg,
          ),
          child: Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.socialHandle,
                borderRadius: BorderRadius.circular(AppRadii.chip),
              ),
            ),
          ),
        ),
        if (tall) Expanded(child: body) else Flexible(child: body),
      ],
    );
  }
}

/// A sheet's title and the line under it.
class SocialSheetHeading extends StatelessWidget {
  const SocialSheetHeading({required this.title, this.body, super.key});

  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Text(title, style: AppTextStyles.sheetTitle),
      if (body case final body?) ...<Widget>[
        const SizedBox(height: AppSpacing.s6),
        Text(body, style: AppTextStyles.sheetBody),
      ],
    ],
  );
}

/// A popup for one person, titled with their name, with a pill for each
/// thing that can be done about them. Gives the value of the one chosen.
Future<T?> showSocialPersonSheet<T>(
  BuildContext context, {
  required String name,
  required List<({T value, String label, bool danger})> rows,
}) => showAppChoices<T>(
  context,
  title: name,
  choices: <AppChoice<T>>[
    for (final row in rows)
      AppChoice<T>(
        label: row.label,
        value: row.value,
        destructive: row.danger,
        pillKey: ValueKey<String>('person-row-${row.label}'),
      ),
  ],
);

/// Asks before something is done. True when the action was chosen.
Future<bool> askSocialConfirm(
  BuildContext context, {
  required String title,
  required String actionLabel,
  String? body,
  bool danger = false,
}) => showAppConfirm(
  context,
  title: title,
  message: body,
  confirmLabel: actionLabel,
  destructive: danger,
);

/// The ⋮ at a row's right end.
class SocialMoreButton extends StatelessWidget {
  const SocialMoreButton({
    required this.onPressed,
    required this.tooltip,
    super.key,
  });

  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: const AppIcon(
      AppIconAsset.moreVert,
      size: AppSizes.iconMd,
      color: AppColors.textTertiary,
    ),
  );
}
