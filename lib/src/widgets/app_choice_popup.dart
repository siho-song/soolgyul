import 'dart:ui' show ImageFilter;

import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../design/app_tokens.dart';
import '../design/app_typography.dart';
import 'app_icon.dart';

/// Whether an iPhone gets the system's own action sheet and alert. Tests and
/// the screen-capture harness set it false so the app's own glass popup is
/// drawn on any platform.
bool appNativeDialogs = true;

const _cancelLabel = '취소';

/// One pill of a choice popup. [selected] marks the current option;
/// [pillKey] lets a test find the pill (default `choice-<label>`).
@immutable
class AppChoice<T> {
  const AppChoice({
    required this.label,
    required this.value,
    this.destructive = false,
    this.selected = false,
    this.pillKey,
  });

  final String label;
  final T value;
  final bool destructive;
  final bool selected;
  final Key? pillKey;
}

/// The title is as large as the pills' labels, on iPhone too.
final _nativeTitle = CNDialogTextStyle(
  fontSize: AppTextStyles.socialName.fontSize,
  fontWeight: FontWeight.w700,
);
final _nativeAction = CNDialogTextStyle(
  fontSize: AppTextStyles.socialName.fontSize,
);

bool get _native =>
    appNativeDialogs && !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// Asks for one pick in a popup in the middle of the screen. Gives the value
/// of the pill tapped, or null on 취소 or a tap outside.
///
/// An iPhone gets the system's action sheet (it cannot show a check, so the
/// chosen one's label ends with " \u2713"); elsewhere the app's glass popup.
Future<T?> showAppChoices<T>(
  BuildContext context, {
  String? title,
  String? message,
  required List<AppChoice<T>> choices,
}) async {
  if (_native) {
    try {
      final index = await CNActionSheet.show<int>(
        context: context,
        title: title,
        message: message,
        cancelLabel: _cancelLabel,
        throwOnFailure: true,
        titleStyle: _nativeTitle,
        actionStyle: _nativeAction,
        actions: <CNActionSheetAction<int>>[
          for (var i = 0; i < choices.length; i++)
            CNActionSheetAction<int>(
              label: choices[i].selected
                  ? '${choices[i].label} \u2713'
                  : choices[i].label,
              value: i,
              isDestructive: choices[i].destructive,
            ),
        ],
      );
      return index == null ? null : choices[index].value;
    } catch (_) {
      // The native sheet could not be shown: draw ours instead.
    }
  }
  if (!context.mounted) return null;
  return _showGlass<T>(
    context,
    title: title,
    message: message,
    choices: choices,
  );
}

/// Asks a yes/no in the same popup. True when [confirmLabel] was chosen.
Future<bool> showAppConfirm(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  bool destructive = false,
  Key? confirmKey,
}) async {
  if (_native) {
    try {
      final result = await CNAlert.show<bool>(
        context: context,
        title: title,
        message: message,
        throwOnFailure: true,
        titleStyle: _nativeTitle,
        actionStyle: _nativeAction,
        actions: <CNAlertAction<bool>>[
          const CNAlertAction<bool>(
            label: _cancelLabel,
            value: false,
            isCancel: true,
          ),
          CNAlertAction<bool>(
            label: confirmLabel,
            value: true,
            isDestructive: destructive,
            isDefault: !destructive,
          ),
        ],
      );
      return result?.value ?? false;
    } catch (_) {
      // Draw ours instead.
    }
  }
  if (!context.mounted) return false;
  return await _showGlass<bool>(
        context,
        title: title,
        message: message,
        choices: <AppChoice<bool>>[
          AppChoice<bool>(
            label: confirmLabel,
            value: true,
            destructive: destructive,
            pillKey: confirmKey ?? const ValueKey<String>('confirm-action'),
          ),
        ],
      ) ??
      false;
}

Future<T?> _showGlass<T>(
  BuildContext context, {
  required String? title,
  required String? message,
  required List<AppChoice<T>> choices,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: true,
  barrierLabel: _cancelLabel,
  barrierColor: AppChoicePopup.scrim,
  transitionDuration: AppDurations.standard,
  pageBuilder: (context, _, _) =>
      _GlassPopup<T>(title: title, message: message, choices: choices),
  transitionBuilder: (context, animation, _, child) {
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOut);
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(
          begin: AppChoicePopup.scaleFrom,
          end: 1,
        ).animate(curved),
        child: child,
      ),
    );
  },
);

class _GlassPopup<T> extends StatelessWidget {
  const _GlassPopup({
    required this.title,
    required this.message,
    required this.choices,
  });

  final String? title;
  final String? message;
  final List<AppChoice<T>> choices;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppChoicePopup.margin),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppChoicePopup.maxWidth),
          child: _panel(context),
        ),
      ),
    ),
  );

  Widget _panel(BuildContext context) {
    final radius = BorderRadius.circular(AppChoicePopup.radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: AppChoicePopup.shadow,
            blurRadius: AppChoicePopup.shadowBlur,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: AppChoicePopup.panelBlur,
            sigmaY: AppChoicePopup.panelBlur,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppChoicePopup.panelFill,
              borderRadius: radius,
              border: Border.all(color: AppChoicePopup.panelEdge),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (title != null || message != null) _header(),
                    for (final choice in choices) ...<Widget>[
                      _Pill(
                        key:
                            choice.pillKey ??
                            ValueKey<String>('choice-${choice.label}'),
                        label: choice.label,
                        destructive: choice.destructive,
                        selected: choice.selected,
                        onPressed: () =>
                            Navigator.of(context).pop(choice.value),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    _Pill(
                      key: const ValueKey<String>('choice-cancel'),
                      label: _cancelLabel,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() => Padding(
    padding: const EdgeInsets.only(
      top: AppSpacing.xs,
      bottom: AppSpacing.md,
      left: AppSpacing.sm,
      right: AppSpacing.sm,
    ),
    child: Column(
      children: <Widget>[
        if (title != null)
          Text(
            title!,
            textAlign: TextAlign.center,
            style: AppTextStyles.socialName.copyWith(
              color: AppColors.textPrimary,
            ),
          ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              message!,
              textAlign: TextAlign.center,
              style: AppTextStyles.caption,
            ),
          ),
      ],
    ),
  );
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.onPressed,
    this.destructive = false,
    this.selected = false,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;
  final bool destructive;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.chip);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: AppChoicePopup.pillFill,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          splashColor: AppChoicePopup.pillPressed,
          highlightColor: AppChoicePopup.pillPressed,
          child: SizedBox(
            height: AppChoicePopup.pillHeight,
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xxxl,
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.socialName.copyWith(
                      color: destructive
                          ? AppColors.socialDanger
                          : AppColors.textPrimary,
                    ),
                  ),
                ),
                if (selected)
                  const Positioned(
                    right: AppSpacing.lg,
                    child: AppIcon(
                      AppIconAsset.check,
                      size: AppChoicePopup.checkSize,
                      color: AppColors.actionPrimary,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
