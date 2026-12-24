import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../widgets/app_icon.dart';

/// The round camera at the end of a search bar: photograph the label
/// instead of typing the name.
class LabelScanButton extends StatelessWidget {
  const LabelScanButton({
    required this.onPressed,
    required this.label,
    super.key,
  });

  /// Its width and height.
  static const double diameter = 44;

  /// `null` disables the button (a scan is already running).
  final VoidCallback? onPressed;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onPressed != null,
    label: label,
    onTap: onPressed,
    child: SizedBox.square(
      dimension: diameter,
      child: Material(
        color: AppColors.actionPrimary,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          excludeFromSemantics: true,
          onTap: onPressed,
          child: const Center(
            child: AppIcon(
              AppIconAsset.camera,
              size: AppSizes.iconMd,
              color: AppColors.textOnPrimary,
            ),
          ),
        ),
      ),
    ),
  );
}
