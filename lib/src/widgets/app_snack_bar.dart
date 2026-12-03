import 'dart:async';

import 'package:flutter/material.dart';

import '../design/app_tokens.dart';
import 'app_icon.dart';
import 'kept_text.dart';

// A failure's notice is worded by failureLine, which a screen showing one
// needs with the notice.
export 'failure_words.dart';

/// Shows the app's notice at the bottom of the screen, replacing one still
/// up. Its second sentence starts on its own line. [actionLabel] with
/// [onAction] adds one action at the right, such as 실행 취소. [success]
/// marks a notice that something was done, with a check in place of the ⓘ.
/// [liftBy] raises it over a button the page keeps at its bottom.
void showAppSnackBar(
  BuildContext context,
  String message, {
  bool success = false,
  String? actionLabel,
  VoidCallback? onAction,
  double liftBy = 0,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      appSnackBar(
        message,
        success: success,
        actionLabel: actionLabel,
        onAction: onAction,
        liftBy: liftBy,
      ),
    );
}

/// Takes down the notice on screen, when what it says stopped being true.
void hideAppSnackBar(BuildContext context) =>
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();

SnackBar appSnackBar(
  String message, {
  bool success = false,
  String? actionLabel,
  VoidCallback? onAction,
  double liftBy = 0,
}) => SnackBar(
  margin: liftBy == 0
      ? null
      : EdgeInsets.fromLTRB(
          _floatingMargin.left,
          _floatingMargin.top,
          _floatingMargin.right,
          _floatingMargin.bottom + liftBy,
        ),
  content: _NoticeLine(message: message, success: success),
  // A notice with 실행 취소 goes down on its own like any other; Flutter
  // keeps one with an action up until it is closed unless told not to.
  persist: false,
  action: actionLabel == null || onAction == null
      ? null
      : SnackBarAction(label: actionLabel, onPressed: onAction),
);

/// Where a floating notice rests when it is given no margin of its own.
const _floatingMargin = EdgeInsets.fromLTRB(15, 5, 15, 10);

/// A notice's icon and words.
class _NoticeLine extends StatelessWidget {
  const _NoticeLine({required this.message, required this.success});

  final String message;
  final bool success;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      AppIcon(
        success ? AppIconAsset.check : AppIconAsset.info,
        size: AppSizes.iconMd,
        color: AppColors.actionPrimary,
      ),
      const SizedBox(width: AppSpacing.s10),
      Expanded(child: KeptText(message, sentencePerLine: true)),
    ],
  );
}

/// The notice of [showAppSnackBar] drawn over everything on screen, an open
/// sheet included: for a sheet that covers where the page's notice rests.
/// [liftBy] sets it on the sheet's top edge, that far from the screen's
/// bottom, so it covers none of the sheet. It goes by itself after
/// [duration] and takes no taps.
void showAppNoticeOnTop(
  BuildContext context,
  String message, {
  double liftBy = 0,
  Duration duration = const Duration(seconds: 4),
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  // A new notice replaces one still up, as on the page.
  hideAppNoticeOnTop();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _NoticeOnTop(
      message: message,
      liftBy: liftBy,
      duration: duration,
      onGone: () {
        if (_noticeOnTop != entry) return;
        _noticeOnTop = null;
        entry.remove();
      },
    ),
  );
  _noticeOnTop = entry;
  overlay.insert(entry);
}

/// The notice [showAppNoticeOnTop] has up, if any.
OverlayEntry? _noticeOnTop;

/// Takes down the notice [showAppNoticeOnTop] has up, when what it says
/// stopped being true.
void hideAppNoticeOnTop() {
  final entry = _noticeOnTop;
  _noticeOnTop = null;
  if (entry != null && entry.mounted) entry.remove();
}

class _NoticeOnTop extends StatefulWidget {
  const _NoticeOnTop({
    required this.message,
    required this.liftBy,
    required this.duration,
    required this.onGone,
  });

  final String message;
  final double liftBy;
  final Duration duration;
  final VoidCallback onGone;

  @override
  State<_NoticeOnTop> createState() => _NoticeOnTopState();
}

class _NoticeOnTopState extends State<_NoticeOnTop> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, widget.onGone);
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).snackBarTheme;
    return Positioned(
      left: 0,
      right: 0,
      bottom: widget.liftBy,
      child: IgnorePointer(
        child: SafeArea(
          top: false,
          bottom: widget.liftBy == 0,
          child: Padding(
            padding: _floatingMargin,
            child: Material(
              key: const ValueKey<String>('app-notice-on-top'),
              color: theme.backgroundColor,
              elevation: theme.elevation ?? 2,
              shape: theme.shape,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: DefaultTextStyle(
                  style: theme.contentTextStyle ?? const TextStyle(),
                  child: _NoticeLine(message: widget.message, success: false),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
