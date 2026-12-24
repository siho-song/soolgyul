import 'package:flutter/material.dart';

import 'app_brand_logo.dart';

/// 결이 walking on the spot over the brand's name, as the app opens. The
/// walk is one moving picture, so the screen that follows the opening one
/// carries on the same steps.
class AppSplash extends StatelessWidget {
  const AppSplash({super.key});

  /// Two steps in 700 ms (14 pictures), over and over.
  static const walkAsset = 'assets/mascot/gyeol_walk.webp';

  /// Two rounds of the walk: the least the opening screen stays.
  static const shown = Duration(milliseconds: 1400);

  @override
  Widget build(BuildContext context) => Center(
    key: const ValueKey<String>('app-splash'),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          walkAsset,
          height: 88,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
        ),
        const SizedBox(height: 12),
        Image.asset(AppBrandLogo.assetPath, width: 92, semanticLabel: '술결'),
      ],
    ),
  );
}
