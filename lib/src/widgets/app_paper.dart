import 'package:flutter/material.dart';

import '../design/app_tokens.dart';

/// The smooth cream ground every page lies on. A page that opens over
/// another brings its own, so nothing shows through while it slides in.
class AppPaper extends StatelessWidget {
  const AppPaper({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: AppColors.surfaceCanvas, child: child);
}

/// A page of its own, outside the app's shared screen (the label reading
/// and its results), on the same ground: a scaffold that lets it show.
class AppPaperScaffold extends StatelessWidget {
  const AppPaperScaffold({required this.body, this.appBar, super.key});

  final PreferredSizeWidget? appBar;
  final Widget body;

  @override
  Widget build(BuildContext context) => AppPaper(
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: appBar,
      body: body,
    ),
  );
}
