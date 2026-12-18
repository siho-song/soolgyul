import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_sheet.dart' show appSheetPadding, showAppSheet;
import 'social_ui.dart' show SocialButton, SocialTone;

/// One row of the visibility sheet. [id] keys the row for tests.
@immutable
class VisibilityOption<T> {
  const VisibilityOption({
    required this.id,
    required this.value,
    required this.title,
    required this.icon,
  });

  final String id;
  final T value;
  final String title;
  final AppIconAsset icon;
}

/// A bottom sheet of a few rows with one radio each, and 확인. Gives the
/// value of the row chosen when 확인 is tapped; null when the sheet is
/// dismissed.
Future<T?> showVisibilitySheet<T>(
  BuildContext context, {
  required String title,
  required List<VisibilityOption<T>> options,
  required T selected,
}) => showAppSheet<T>(
  context: context,
  builder: (_) =>
      _VisibilitySheet<T>(title: title, options: options, selected: selected),
);

class _VisibilitySheet<T> extends StatefulWidget {
  const _VisibilitySheet({
    required this.title,
    required this.options,
    required this.selected,
  });

  final String title;
  final List<VisibilityOption<T>> options;
  final T selected;

  @override
  State<_VisibilitySheet<T>> createState() => _VisibilitySheetState<T>();
}

class _VisibilitySheetState<T> extends State<_VisibilitySheet<T>> {
  late T _selected = widget.selected;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: appSheetPadding(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            widget.title,
            textAlign: TextAlign.center,
            style: AppTextStyles.sheetTitle,
          ),
          const SizedBox(height: AppSpacing.lg),
          for (final (index, option) in widget.options.indexed) ...<Widget>[
            if (index > 0)
              const Divider(
                height: 1,
                thickness: 1,
                color: AppColors.borderSubtle,
              ),
            _OptionRow(
              option: option,
              chosen: option.value == _selected,
              onTap: () => setState(() => _selected = option.value),
            ),
          ],
          const SizedBox(height: AppSpacing.xxl),
          SocialButton(
            key: const ValueKey<String>('visibility-confirm'),
            label: '확인',
            tone: SocialTone.sand,
            onPressed: () => Navigator.of(context).pop(_selected),
          ),
        ],
      ),
    ),
  );
}

class _OptionRow<T> extends StatelessWidget {
  const _OptionRow({
    required this.option,
    required this.chosen,
    required this.onTap,
  });

  final VisibilityOption<T> option;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    inMutuallyExclusiveGroup: true,
    selected: chosen,
    child: InkWell(
      key: ValueKey<String>('visibility-${option.id}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Row(
          children: <Widget>[
            Container(
              width: AppSizes.optionIconBox,
              height: AppSizes.optionIconBox,
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(AppRadii.optionIcon),
              ),
              child: Center(
                child: AppIcon(
                  option.icon,
                  size: 22,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(option.title, style: AppTextStyles.socialName),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            _Radio(chosen: chosen),
          ],
        ),
      ),
    ),
  );
}

class _Radio extends StatelessWidget {
  const _Radio({required this.chosen});

  final bool chosen;

  @override
  Widget build(BuildContext context) => Container(
    width: 24,
    height: 24,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: chosen ? AppColors.actionPrimary : null,
      border: chosen
          ? null
          : Border.all(color: AppColors.controlInactive, width: 2),
    ),
    child: chosen
        ? Center(
            child: Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.textOnPrimary,
              ),
            ),
          )
        : null,
  );
}
