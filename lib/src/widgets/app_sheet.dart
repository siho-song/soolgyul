import 'package:flutter/material.dart';

import '../design/app_tokens.dart';
import '../design/app_typography.dart';
import 'kept_text.dart';

/// Opens the app's bottom sheet. Every sheet (a short question, a short
/// form, a search, a long list) opens through it, so they all look and move
/// alike. A question that only wants a yes or no opens as a popup instead
/// (`showAppDialog`).
///
/// A sheet sits on the bottom edge with its top corners rounded and a drag
/// handle above its centred title. A sheet holding a search or a long list
/// passes [tall]: it fills most of the screen on the canvas colour. One that
/// is only read, with pictures on light grounds, takes that colour at its own
/// height with [onCanvas].
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool tall = false,
  bool onCanvas = false,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: tall || onCanvas
      ? AppColors.surfaceCanvas
      : AppColors.surfacePrimary,
  elevation: 0,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.sheet)),
  ),
  builder: tall
      ? (context) =>
            FractionallySizedBox(heightFactor: .9, child: builder(context))
      : builder,
);

/// Opens a tall sheet holding one long list. The list scrolls inside the
/// sheet; pulled down from its top, it takes the sheet down with it, and let
/// go low or flicked down, the sheet closes, as sheets do in other apps.
Future<T?> showAppScrollingSheet<T>({
  required BuildContext context,
  required Widget Function(BuildContext context, ScrollController controller)
  builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: AppColors.surfaceCanvas,
  showDragHandle: true,
  builder: (context) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: .9,
    maxChildSize: .9,
    // Reaching the bottom closes the sheet; a snap lands at the top or there.
    minChildSize: 0,
    snap: true,
    builder: builder,
  ),
);

/// The space a short sheet's content keeps from the sheet's edges, and
/// above the keyboard when one is open.
EdgeInsets appSheetPadding(BuildContext context) => EdgeInsets.fromLTRB(
  AppSpacing.sheetX,
  AppSpacing.sm,
  AppSpacing.sheetX,
  AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
);

/// For a sheet that opens to type in: its field takes [sheetFocus], and the
/// keyboard rises once the sheet has finished sliding up, not while it
/// moves, so the sheet does not jump about on its way in.
mixin FocusWhenSheetOpens<T extends StatefulWidget> on State<T> {
  /// Handed to the sheet's field; the mixin disposes it.
  final sheetFocus = FocusNode();

  Animation<double>? _entrance;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final entrance = ModalRoute.of(context)?.animation;
    if (entrance == _entrance) return;
    _entrance?.removeStatusListener(_entranceChanged);
    _entrance = entrance;
    if (entrance == null || entrance.isCompleted) {
      sheetFocus.requestFocus();
    } else {
      entrance.addStatusListener(_entranceChanged);
    }
  }

  void _entranceChanged(AnimationStatus status) {
    if (!status.isCompleted) return;
    _entrance?.removeStatusListener(_entranceChanged);
    if (mounted) sheetFocus.requestFocus();
  }

  @override
  void dispose() {
    _entrance?.removeStatusListener(_entranceChanged);
    sheetFocus.dispose();
    super.dispose();
  }
}

/// A sheet's centred title and the sentence or two under it.
class AppSheetHeading extends StatelessWidget {
  const AppSheetHeading({required this.title, this.description, super.key});

  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      KeptText(
        title,
        textAlign: TextAlign.center,
        style: AppTextStyles.sheetTitle,
      ),
      if (description case final description?) ...<Widget>[
        const SizedBox(height: AppSpacing.sm),
        KeptText(
          description,
          textAlign: TextAlign.center,
          style: AppTextStyles.sheetBody,
        ),
      ],
    ],
  );
}

/// What a sheet shows: a title, a sentence or two, then its buttons: the
/// main one full width (`AppButtonSize.sheet`), and under it a quieter one
/// written only in words (`AppButtonVariant.tertiary`, `AppButtonSize.popup`).
class AppSheetBody extends StatelessWidget {
  const AppSheetBody({
    required this.title,
    required this.body,
    required this.children,
    super.key,
  });

  final String title;
  final String body;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: appSheetPadding(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppSheetHeading(title: title, description: body),
          const SizedBox(height: AppSpacing.xxxl),
          ...children,
        ],
      ),
    ),
  );
}
