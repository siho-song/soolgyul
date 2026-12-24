import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/kept_text.dart';

/// A search that found nothing: 결이's face, one line, and [action] under it.
class DrinkSearchEmpty extends StatelessWidget {
  const DrinkSearchEmpty({required this.message, this.action, super.key});

  static const faceAsset = 'assets/mascot/gyeol_face.webp';

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.lg,
      vertical: 64,
    ),
    child: Column(
      children: <Widget>[
        Image.asset(faceAsset, width: 72, excludeFromSemantics: true),
        const SizedBox(height: AppSpacing.lg),
        KeptText(
          message,
          textAlign: TextAlign.center,
          style: AppTextStyles.searchEmptyLine,
        ),
        if (action case final action?) ...<Widget>[
          const SizedBox(height: AppSpacing.xl),
          action,
        ],
      ],
    ),
  );
}

/// The brown pill with a camera under an empty search.
class LabelPhotoPill extends StatelessWidget {
  const LabelPhotoPill({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.actionPrimary,
      foregroundColor: AppColors.textOnPrimary,
      minimumSize: const Size(0, AppSizes.minimumTapTarget),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      shape: const StadiumBorder(),
      textStyle: AppTextStyles.searchEmptyAction,
    ),
    icon: const AppIcon(
      AppIconAsset.camera,
      size: AppSizes.iconMd,
      color: AppColors.textOnPrimary,
    ),
    label: Text(label),
  );
}
