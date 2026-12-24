import 'package:flutter/material.dart';

import '../design/app_tokens.dart';

/// The app's icons drawn in their own colours, which no tint changes.
enum AppColourIconAsset {
  /// 기록하기.
  pencil('pencil'),

  /// 재음용 의사: the member would drink it again.
  heart('heart'),

  /// Not saved: an outline, brown on a light ground.
  bookmark('bookmark'),

  /// Not saved, on a brown button: the same outline in cream.
  bookmarkCream('bookmark_cream'),

  /// Saved.
  bookmarkFill('bookmark_fill'),

  /// 공개 범위: friends, or the member alone.
  friends('friends'),
  private('private');

  const AppColourIconAsset(this._file);

  final String _file;

  String get path => 'assets/icons/colour/$_file.webp';
}

class AppColourIcon extends StatelessWidget {
  const AppColourIcon(this.icon, {this.size = AppSizes.iconMd, super.key});

  final AppColourIconAsset icon;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    icon.path,
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
  );
}

/// The bookmark of everything a member saves: a bottle, a card, a term.
/// Filling and emptying it swaps the two with a small pop.
class SaveMark extends StatelessWidget {
  const SaveMark({
    required this.saved,
    this.size = AppSizes.iconMd,
    this.onBrown = false,
    super.key,
  });

  final bool saved;
  final double size;

  /// On a brown button, where a brown outline would not be seen.
  final bool onBrown;

  @override
  Widget build(BuildContext context) {
    final icon = saved
        ? AppColourIconAsset.bookmarkFill
        : onBrown
        ? AppColourIconAsset.bookmarkCream
        : AppColourIconAsset.bookmark;
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppDurations.standard,
      switchInCurve: Curves.easeOutBack,
      transitionBuilder: (child, animation) =>
          ScaleTransition(scale: animation, child: child),
      child: AppColourIcon(icon, key: ValueKey<bool>(saved), size: size),
    );
  }
}
