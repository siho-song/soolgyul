import 'package:flutter/material.dart';

import '../../../../widgets/app_splash.dart';

/// The app's first frame while the saved session is being checked: the
/// opening screen again, so the one follows the other without a seam.
class AppLoadingScreen extends StatelessWidget {
  const AppLoadingScreen({super.key});

  @override
  Widget build(BuildContext context) => const KeyedSubtree(
    key: ValueKey<String>('app-loading'),
    child: AppSplash(),
  );
}
