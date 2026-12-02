import 'package:flutter/material.dart';

import '../../../../widgets/app_splash.dart';

/// The app's first frame while the saved session is being checked: the
/// opening screen's waves, standing as its animation ended, so the one
/// screen follows the other without a seam.
class AppLoadingScreen extends StatelessWidget {
  const AppLoadingScreen({super.key});

  @override
  Widget build(BuildContext context) => const KeyedSubtree(
    key: ValueKey<String>('app-loading'),
    child: AppSplash(animate: false),
  );
}
