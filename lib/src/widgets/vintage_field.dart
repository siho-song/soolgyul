import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/app_tokens.dart';
import '../design/app_typography.dart';
import 'app_selection_mark.dart';
import 'app_text_field.dart';

/// A wine's 빈티지: NV by default; choosing 빈티지 opens a small box for the
/// four-digit year and its keypad, and going back to NV empties it. Used
/// where a record's wine is chosen and on the record's tasting note.
class VintageField extends StatefulWidget {
  const VintageField({
    required this.controller,
    required this.nonVintage,
    required this.keyPrefix,
    this.focusNode,
    this.hasError = false,
    super.key,
  });

  /// The year as typed, digits only.
  final TextEditingController controller;

  /// Whether the wine is taken as NV.
  final ValueNotifier<bool> nonVintage;

  /// Prefix of the keys the choices and the box are found by in tests.
  final String keyPrefix;

  /// The box's focus, when the screen moves it; the field keeps its own
  /// otherwise.
  final FocusNode? focusNode;

  /// Edges the year box in red, for a year that cannot be kept.
  final bool hasError;

  @override
  State<VintageField> createState() => _VintageFieldState();
}

class _VintageFieldState extends State<VintageField> {
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  @override
  void dispose() {
    _ownFocus?.dispose();
    super.dispose();
  }

  void _choose({required bool nv}) {
    if (nv == widget.nonVintage.value) return;
    widget.nonVintage.value = nv;
    if (nv) {
      widget.controller.clear();
      _focus.unfocus();
    } else {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _focus.requestFocus(),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: widget.nonVintage,
    builder: (context, nv, _) => SizedBox(
      height: 36,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _Choice(
            key: ValueKey<String>('${widget.keyPrefix}-nv'),
            label: 'NV',
            selected: nv,
            onTap: () => _choose(nv: true),
          ),
          const SizedBox(width: AppSpacing.lg),
          _Choice(
            key: ValueKey<String>('${widget.keyPrefix}-vintage-choice'),
            label: '빈티지',
            selected: !nv,
            onTap: () => _choose(nv: false),
          ),
          if (!nv) ...<Widget>[
            const SizedBox(width: AppSpacing.sm),
            SizedBox(
              width: 66,
              child: AppTextField(
                key: ValueKey<String>('${widget.keyPrefix}-vintage-year'),
                controller: widget.controller,
                focusNode: _focus,
                hintText: '2013',
                size: AppTextFieldSize.small,
                horizontalPadding: AppSpacing.sm,
                verticalPadding: AppSpacing.s6,
                textAlign: TextAlign.center,
                hasError: widget.hasError,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// One of NV and 빈티지: the round mark and its word, tapped as one.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AppSelectionMark(selected: selected),
        const SizedBox(width: AppSpacing.s6),
        Text(label, style: AppTextStyles.supportFieldLabel),
      ],
    ),
  );
}
