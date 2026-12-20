import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_choice_popup.dart';
import '../../../../widgets/app_menu.dart';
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

  /// The photo at [url] as an avatar of [size] decodes it, so one warmed
  /// ahead is the one the avatar finds.
  static ImageProvider imageFor(
    String url, {
    required double size,
    required double pixelRatio,
  }) => ResizeImage.resizeIfNeeded(
    (size * pixelRatio).ceil(),
    null,
    networkImageProvider(url),
  );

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
        image: imageFor(
          url,
          size: size,
          pixelRatio: MediaQuery.devicePixelRatioOf(context),
        ),
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => face,
      ),
    );
  }
}

/// A menu under the ⋯ of one person, with a row for each thing that can be
/// done about them and no title. Gives the value of the one chosen.
Future<T?> showSocialPersonMenu<T>(
  BuildContext context, {
  required Rect anchor,
  required List<({T value, String label, bool danger})> rows,
}) => showAppMenu<T>(
  context,
  anchor: anchor,
  items: <AppMenuItem<T>>[
    for (final row in rows)
      AppMenuItem<T>(
        label: row.label,
        value: row.value,
        destructive: row.danger,
        itemKey: ValueKey<String>('person-row-${row.label}'),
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

/// The ⋯ at a row's right end. [onPressed] gets the button's own context, to
/// anchor a menu under it.
class SocialMoreButton extends StatelessWidget {
  const SocialMoreButton({
    required this.onPressed,
    required this.tooltip,
    super.key,
  });

  final ValueChanged<BuildContext> onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) => Builder(
    builder: (context) => IconButton(
      tooltip: tooltip,
      onPressed: () => onPressed(context),
      icon: const AppIcon(
        AppIconAsset.more,
        size: AppSizes.iconMd,
        color: AppColors.textTertiary,
      ),
    ),
  );
}

/// A person on one line: the face, the name, and what can be done about
/// them at the end.
class SocialPersonRow extends StatelessWidget {
  const SocialPersonRow({
    required this.name,
    this.photoUrl,
    this.tone,
    this.trailing,
    this.avatarSize = AppSizes.socialAvatar,
    super.key,
  });

  final String name;
  final double avatarSize;
  final String? photoUrl;
  final int? tone;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      SocialAvatar(name, size: avatarSize, tone: tone, photoUrl: photoUrl),
      const SizedBox(width: AppSpacing.md),
      Expanded(
        child: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.socialName,
        ),
      ),
      if (trailing case final trailing?) ...<Widget>[
        const SizedBox(width: AppSpacing.sm),
        trailing,
      ],
    ],
  );
}
