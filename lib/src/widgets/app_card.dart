import 'package:flutter/material.dart';

import '../design/app_tokens.dart';
import 'app_icon.dart';

/// A white card on the page's cream, softly lifted, as the home's. Each of
/// its [children] is a row of its own, a hairline between two of them. A row
/// keeps [inset] from the card's sides itself, so a tap colours it from edge
/// to edge.
class AppCard extends StatelessWidget {
  const AppCard({required this.children, super.key});

  final List<Widget> children;

  /// The room a row keeps from the card's left and right edges.
  static const inset = AppSpacing.s14;

  static const radius = BorderRadius.all(Radius.circular(AppRadii.pageCard));
  static const decoration = BoxDecoration(
    color: AppColors.surfaceCard,
    borderRadius: radius,
    boxShadow: AppShadows.card,
  );

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: decoration,
    child: Material(
      type: MaterialType.transparency,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final (index, child) in children.indexed) ...<Widget>[
            if (index > 0)
              const Divider(
                height: 1,
                thickness: 1,
                indent: inset,
                endIndent: inset,
                color: AppColors.borderSubtle,
              ),
            child,
          ],
        ],
      ),
    ),
  );
}

/// A row of an [AppCard] that leads somewhere: its picture, its name and an
/// arrow, or [trailing] in the arrow's place.
class AppCardRow extends StatelessWidget {
  const AppCardRow({
    required this.title,
    required this.onPressed,
    this.leading,
    this.trailing,
    super.key,
  });

  static const height = 54.0;
  static const titleStyle = TextStyle(
    fontSize: 15,
    height: 1.4,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  final String title;
  final VoidCallback? onPressed;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: height),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppCard.inset),
          child: Row(
            children: <Widget>[
              if (leading case final leading?) ...<Widget>[
                leading,
                const SizedBox(width: AppSpacing.md),
              ],
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: titleStyle,
                ),
              ),
              trailing ?? const AppCardArrow(),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The small quiet arrow at a card row's end.
class AppCardArrow extends StatelessWidget {
  const AppCardArrow({super.key});

  @override
  Widget build(BuildContext context) => const AppIcon(
    AppIconAsset.next,
    size: AppSizes.iconSm,
    color: AppColors.textTertiary,
  );
}

/// A few brown words that do something, with a full tap target around them.
class AppCardAction extends StatelessWidget {
  const AppCardAction({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: AppColors.actionPrimary,
      minimumSize: const Size(56, AppSizes.minimumTapTarget),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
      textStyle: const TextStyle(
        fontFamily: AppFonts.body,
        fontFamilyFallback: AppFonts.fallback,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    ),
    child: Text(label),
  );
}
