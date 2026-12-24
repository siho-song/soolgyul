import 'package:flutter/material.dart';

import '../design/app_tokens.dart';
import '../design/app_typography.dart';
import 'kept_text.dart';

/// Opens a popup in the middle of the screen: a short question answered
/// with a yes or no, or a notice to confirm. Anything longer, or holding a
/// form or a list, opens as a sheet (`showAppSheet`). It is the app's own
/// card on every phone.
///
/// A popup that must be answered passes [dismissible] false: a tap outside
/// does not close it.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool dismissible = true,
}) => showDialog<T>(
  context: context,
  barrierDismissible: dismissible,
  builder: builder,
);

/// What a popup shows, centred: a title, a sentence or two, then its buttons
/// (`AppButtonSize.popup`). Two buttons sit side by side, the way back
/// (`AppButtonVariant.neutral`) first and the action second, in red
/// (`AppButtonVariant.destructive`) where it deletes for good; one button
/// fills the width.
///
/// [below] sits under the sentence, such as links to the documents the popup
/// asks about.
class AppDialogBody extends StatelessWidget {
  const AppDialogBody({
    required this.title,
    required this.actions,
    this.body,
    this.below,
    super.key,
  });

  final String title;
  final String? body;
  final Widget? below;
  final List<Widget> actions;

  static const _maxWidth = 400.0;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: AppColors.surfacePrimary,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadii.popup)),
    ),
    insetPadding: const EdgeInsets.all(AppSpacing.sheetX),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _maxWidth),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.xxxl,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            KeptText(
              title,
              style: AppTextStyles.popupTitle,
              textAlign: TextAlign.center,
            ),
            if (body case final body?) ...<Widget>[
              const SizedBox(height: AppSpacing.s10),
              KeptText(
                body,
                style: AppTextStyles.sheetBody,
                textAlign: TextAlign.center,
              ),
            ],
            if (below case final below?) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              below,
            ],
            const SizedBox(height: AppSpacing.xxl),
            Row(
              children: <Widget>[
                for (final (index, action) in actions.indexed) ...<Widget>[
                  if (index > 0) const SizedBox(width: AppSpacing.sm),
                  Expanded(child: action),
                ],
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
