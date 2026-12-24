import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/app_tokens.dart';
import '../design/app_typography.dart';
import 'app_icon.dart';
import 'app_icon_button.dart';

/// [searchPill] is the bar over a list of drinks: a warm pill with no
/// outline, its camera a circle at the end.
enum AppTextFieldVariant { outlined, search, searchPill }

/// [small] is the field of a popup: a little lower than [large], with a
/// little less round corners.
enum AppTextFieldSize { small, compact, medium, large }

class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.initialValue,
    this.hintText,
    this.helperText,
    this.onChanged,
    this.onFieldSubmitted,
    this.onClear,
    this.validator,
    this.inputFormatters,
    this.maxLength,
    this.maxLines = 1,
    this.minLines,
    this.expands = false,
    this.keyboardType,
    this.textInputAction,
    this.autofocus = false,
    this.enabled = true,
    this.readOnly = false,
    this.textAlign = TextAlign.start,
    this.textAlignVertical,
    this.textStyle,
    this.hintStyle,
    this.variant = AppTextFieldVariant.outlined,
    this.size = AppTextFieldSize.medium,
    this.isLoading = false,
    this.hasError = false,
    this.borderColor,
    this.trailing,
    this.scrollPadding = const EdgeInsets.all(20),
    this.horizontalPadding = AppSpacing.lg,
    this.verticalPadding,
    this.radius,
    this.fillColor,
    this.focusedColor = AppColors.borderFocused,
  }) : assert(controller == null || initialValue == null);

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? initialValue;
  final String? hintText;
  final String? helperText;

  /// Draws the border in the colour of the error line shown under the
  /// field, so the two read as one.
  final bool hasError;

  /// The border at rest, where the field's own light one is too faint.
  final Color? borderColor;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;
  final VoidCallback? onClear;
  final FormFieldValidator<String>? validator;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;
  final int? maxLines;
  final int? minLines;
  final bool expands;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool autofocus;
  final bool enabled;
  final bool readOnly;
  final TextAlign textAlign;
  final TextAlignVertical? textAlignVertical;
  final TextStyle? textStyle;
  final TextStyle? hintStyle;
  final AppTextFieldVariant variant;
  final AppTextFieldSize size;

  /// The room left and right of the text; a field for a few characters
  /// (a year) takes less.
  final double horizontalPadding;

  /// The room above and below the text when the size's own is too tall,
  /// such as a field inside a line of text.
  final double? verticalPadding;

  /// The corners, where they are not the size's own.
  final double? radius;

  /// The field's face, where it is not white.
  final Color? fillColor;

  /// The border while the field is typed in.
  final Color focusedColor;

  /// Shows a small spinner at the trailing edge, before the clear button.
  final bool isLoading;

  /// A widget at the very end of the field, after the clear button.
  final Widget? trailing;

  /// The room kept around the cursor when the field scrolls into view, as
  /// it does on taking the cursor. More at the bottom keeps a line under
  /// the field, such as its error, in view too.
  final EdgeInsets scrollPadding;

  static const _pillHeight = 55.0;

  @override
  Widget build(BuildContext context) {
    final metrics = _TextFieldMetrics.fromSize(size);
    final pill = variant == AppTextFieldVariant.searchPill;
    final restingBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(
        radius ?? (variant == AppTextFieldVariant.search ? 16 : metrics.radius),
      ),
      borderSide: BorderSide(
        color: variant == AppTextFieldVariant.search
            ? AppColors.actionPrimaryStrong
            : borderColor ?? AppColors.borderSubtle,
        width: variant == AppTextFieldVariant.search ? 1.3 : 1,
      ),
    );
    final focusedBorder = restingBorder.copyWith(
      borderSide: BorderSide(color: focusedColor, width: 1.6),
    );
    const pillBorder = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadii.pill)),
      borderSide: BorderSide.none,
    );
    final border = pill
        ? pillBorder
        : hasError
        ? restingBorder.copyWith(
            borderSide: const BorderSide(
              color: AppColors.statusError,
              width: 1.4,
            ),
          )
        : restingBorder;

    final field = TextFormField(
      controller: controller,
      focusNode: focusNode,
      initialValue: initialValue,
      onChanged: onChanged,
      onFieldSubmitted: onFieldSubmitted,
      validator: validator,
      inputFormatters: inputFormatters,
      maxLength: maxLength,
      maxLines: maxLines,
      minLines: minLines,
      expands: expands,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      autofocus: autofocus,
      enabled: enabled,
      readOnly: readOnly,
      textAlign: textAlign,
      textAlignVertical: textAlignVertical,
      scrollPadding: scrollPadding,
      style:
          textStyle ??
          (pill
              ? metrics.textStyle.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                )
              : metrics.textStyle),
      decoration: InputDecoration(
        hintText: hintText,
        helperText: helperText,
        counterText: maxLength == null ? null : '',
        hintStyle:
            hintStyle ??
            (pill
                ? metrics.hintStyle.copyWith(color: AppColors.textTertiary)
                : metrics.hintStyle),
        filled: true,
        isDense: metrics.dense || pill,
        constraints: pill ? const BoxConstraints(minHeight: _pillHeight) : null,
        // Search fields stand out from the page's paper in white.
        fillColor: switch (variant) {
          AppTextFieldVariant.outlined => fillColor ?? AppColors.surfacePrimary,
          AppTextFieldVariant.search => AppColors.surfaceCard,
          AppTextFieldVariant.searchPill => AppColors.searchBar,
        },
        contentPadding: EdgeInsets.symmetric(
          horizontal: horizontalPadding,
          vertical: verticalPadding ?? (pill ? 16 : metrics.verticalPadding),
        ),
        prefixIcon: pill
            ? const Padding(
                padding: EdgeInsets.only(left: 18, right: AppSpacing.s10),
                child: AppIcon(
                  AppIconAsset.search,
                  size: AppSizes.iconMd,
                  color: AppColors.textTertiary,
                ),
              )
            : variant == AppTextFieldVariant.search
            ? const Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: AppIcon(
                  AppIconAsset.search,
                  size: AppSizes.iconLg,
                  color: AppColors.actionPrimaryStrong,
                ),
              )
            : null,
        suffixIcon: onClear == null && !isLoading && trailing == null
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (isLoading)
                    Padding(
                      padding: EdgeInsets.only(right: onClear == null ? 16 : 4),
                      child: const SizedBox.square(
                        key: ValueKey<String>('app-text-field-loading'),
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.actionPrimaryStrong,
                        ),
                      ),
                    ),
                  if (onClear != null)
                    AppIconButton(
                      icon: AppIconAsset.close,
                      tooltip: '입력 내용 삭제',
                      onPressed: onClear,
                      size: AppIconButtonSize.compact,
                      tone: AppIconButtonTone.neutral,
                    ),
                  if (trailing case final trailing?)
                    Padding(
                      padding: EdgeInsets.only(
                        right: pill ? AppSpacing.s6 : AppSpacing.sm,
                      ),
                      child: trailing,
                    ),
                ],
              ),
        border: border,
        enabledBorder: border,
        // A field marked wrong keeps its mark while it is written in.
        focusedBorder: hasError || pill ? border : focusedBorder,
      ),
    );
    if (variant != AppTextFieldVariant.search) {
      return field;
    }
    // The same soft shadow as the home cards, drawn behind the field.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.control),
        boxShadow: AppShadows.card,
      ),
      child: field,
    );
  }
}

class _TextFieldMetrics {
  const _TextFieldMetrics({
    required this.textStyle,
    required this.hintStyle,
    required this.verticalPadding,
    this.radius = AppRadii.control,
    this.dense = false,
  });

  factory _TextFieldMetrics.fromSize(AppTextFieldSize size) {
    return switch (size) {
      AppTextFieldSize.small => const _TextFieldMetrics(
        textStyle: AppTextStyle(fontSize: 16, color: AppColors.textPrimary),
        hintStyle: AppTextStyle(fontSize: 16, color: AppColors.textHint),
        verticalPadding: 12,
        radius: AppRadii.sm,
        // A field that is not dense is never lower than 48.
        dense: true,
      ),
      AppTextFieldSize.compact => _TextFieldMetrics(
        textStyle: AppTextStyles.body.copyWith(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.w500,
        ),
        hintStyle: AppTextStyles.body.copyWith(
          color: AppColors.textHint,
          fontWeight: FontWeight.w500,
        ),
        verticalPadding: 14,
      ),
      AppTextFieldSize.medium => const _TextFieldMetrics(
        textStyle: AppTextStyles.textFieldText,
        hintStyle: AppTextStyles.textFieldHint,
        verticalPadding: 18,
      ),
      AppTextFieldSize.large => const _TextFieldMetrics(
        textStyle: AppTextStyle(fontSize: 16, color: AppColors.textPrimary),
        hintStyle: AppTextStyle(fontSize: 16, color: AppColors.textHint),
        verticalPadding: 12,
      ),
    };
  }

  final TextStyle textStyle;
  final TextStyle hintStyle;
  final double verticalPadding;
  final double radius;
  final bool dense;
}
