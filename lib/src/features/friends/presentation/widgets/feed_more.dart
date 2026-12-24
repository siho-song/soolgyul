import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_state_view.dart';
import '../../data/friends_words.dart';
import 'social_ui.dart';

/// Loads the next page of a feed by itself, as the member scrolls: once the
/// end of the page they are on is less than a screen away, [loadMore] runs
/// (never while one is running or after one failed; the retry row asks
/// again). It listens to the nearest vertical scrollable above the feed, so
/// the app shell's scroll view and a page's own list both work.
mixin LoadMoreOnScroll<T extends StatefulWidget> on State<T> {
  ScrollPosition? _position;

  /// The controller of the page's own list, when the page holds the list
  /// itself; null where the feed sits inside a scrollable above it.
  ScrollController? get listController => null;

  /// Whether another page is wanted now: there is one, none is on its way
  /// and the last one did not fail.
  bool get moreWanted;

  Future<void> loadMore();

  @override
  void initState() {
    super.initState();
    listController?.addListener(_check);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (listController != null) return;
    final position = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (position == _position) return;
    _position?.removeListener(_check);
    _position = position?..addListener(_check);
  }

  @override
  void dispose() {
    _position?.removeListener(_check);
    listController?.removeListener(_check);
    super.dispose();
  }

  void _check() {
    final controller = listController;
    final position = controller != null
        ? (controller.hasClients ? controller.position : null)
        : _position;
    if (position == null || !position.hasContentDimensions) return;
    if (moreWanted && position.extentAfter < position.viewportDimension) {
      unawaited(loadMore());
    }
  }

  /// Looks again after the list changed: a short page can leave the end
  /// still in view with nothing to scroll.
  void checkNearEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _check();
  });
}

/// What sits under the last note: a small spinner while a page loads, a
/// retry row when it failed, nothing otherwise.
class FeedMoreFooter extends StatelessWidget {
  const FeedMoreFooter({
    required this.loading,
    required this.failed,
    required this.onRetry,
    super.key,
  });

  final bool loading;
  final bool failed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (failed) {
      return Padding(
        key: const ValueKey<String>('feed-more-failed'),
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.md,
          children: <Widget>[
            const Text(FriendsWords.moreFailed, style: AppTextStyles.bodyMuted),
            SocialPill(
              key: const ValueKey<String>('feed-more-retry'),
              label: '다시 시도',
              quiet: true,
              onPressed: onRetry,
            ),
          ],
        ),
      );
    }
    if (loading) {
      return const AppLoadingView(
        key: ValueKey<String>('feed-more-loading'),
        compact: true,
      );
    }
    return const SizedBox.shrink();
  }
}
