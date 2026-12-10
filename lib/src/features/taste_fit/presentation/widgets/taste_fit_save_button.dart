import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../navigation/app_route.dart';
import '../../../../navigation/saved_list_link.dart';
import '../../../../widgets/app_snack_bar.dart';
import '../../../../widgets/app_press_scale.dart';
import '../../../../design/app_typography.dart';
import '../../data/saved_drinks_gateway.dart';

/// The wide save button under a bottle's verdict: a full heart and
/// 저장했어요 while the bottle is among 저장한 술, pressed again to take it
/// out.
class TasteFitSaveButton extends StatefulWidget {
  const TasteFitSaveButton({
    required this.drinkId,
    required this.gateway,
    this.onChanged,
    super.key,
  });

  final String drinkId;
  final SavedDrinksGateway gateway;

  /// Called after the server took a save or its removal.
  final VoidCallback? onChanged;

  @override
  State<TasteFitSaveButton> createState() => _TasteFitSaveButtonState();
}

class _TasteFitSaveButtonState extends State<TasteFitSaveButton> {
  bool? _saved;
  bool _busy = false;
  bool _loadFailed = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TasteFitSaveButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.drinkId != oldWidget.drinkId ||
        widget.gateway != oldWidget.gateway) {
      _saved = null;
      _load();
    }
  }

  /// Reads whether the bottle is saved. The error it failed with, if it
  /// did; the heart then reads it again when pressed.
  Future<Object?> _load() async {
    final request = ++_request;
    setState(() {
      _busy = true;
      _loadFailed = false;
    });
    try {
      final saved = await widget.gateway.isSaved(widget.drinkId);
      if (mounted && request == _request) setState(() => _saved = saved);
      return null;
    } catch (error) {
      if (mounted && request == _request) setState(() => _loadFailed = true);
      return error;
    } finally {
      if (mounted && request == _request) setState(() => _busy = false);
    }
  }

  /// The heart pressed while whether the bottle is saved could not be read:
  /// it reads that again and, the bottle not saved, saves it as an empty
  /// heart's press does; a saved one only shows its filled heart.
  Future<void> _loadAndSave() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final error = await _load();
    if (!mounted) return;
    if (error != null) {
      _tell(messenger, failureLine(error, _addFailedLine));
      return;
    }
    if (_saved == false) await _toggle();
  }

  static const String _addFailedLine = '담지 못했어요. 다시 시도해 주세요.';
  static const String _removeFailedLine = '빼지 못했어요. 다시 시도해 주세요.';

  void _tell(
    ScaffoldMessengerState? messenger,
    String line, {
    bool success = false,
    VoidCallback? onOpen,
  }) => messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      appSnackBar(
        line,
        success: success,
        actionLabel: onOpen == null ? null : savedListOpenLabel,
        onAction: onOpen,
      ),
    );

  Future<void> _toggle() async {
    if (_busy || _saved == null) return;
    final request = ++_request;
    final next = !_saved!;
    // The page may be left before the answer comes; it is told all the same.
    final messenger = ScaffoldMessenger.maybeOf(context);
    final open = openSavedListFrom(context, AppRoute.savedDrinks);
    setState(() => _busy = true);
    try {
      if (next) {
        await widget.gateway.save(widget.drinkId);
      } else {
        await widget.gateway.unsave(widget.drinkId);
      }
      widget.onChanged?.call();
      final shown = mounted && request == _request;
      if (shown) setState(() => _saved = next);
      if (shown || !mounted) {
        _tell(
          messenger,
          next
              ? (open == null
                    ? '저장한 술에 담았어요. 내 정보에서 다시 볼 수 있어요.'
                    : '저장한 술에 담았어요. 바로 확인해 볼까요?')
              : '저장한 술에서 뺐어요.',
          success: true,
          onOpen: next ? open : null,
        );
      }
    } catch (error) {
      if (!mounted || request == _request) {
        _tell(
          messenger,
          failureLine(error, next ? _addFailedLine : _removeFailedLine),
        );
      }
    } finally {
      if (mounted && request == _request) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = _saved == true;
    final onPressed = _busy
        ? null
        : _loadFailed
        ? _loadAndSave
        : _toggle;
    final meaning = _loadFailed
        ? '저장 상태 다시 확인'
        : _saved == null
        ? '저장 여부 확인 중'
        : saved
        ? '저장한 술에서 빼기'
        : '저장한 술에 담기';
    return Semantics(
      key: const ValueKey<String>('taste-fit-save-button'),
      button: true,
      enabled: onPressed != null,
      label: meaning,
      onTap: onPressed,
      excludeSemantics: true,
      child: _SaveFace(
        label: saved ? '저장했어요' : '저장한 술에 담기',
        saved: saved,
        onPressed: onPressed,
      ),
    );
  }
}

/// The wide save button: filled in the save colour while the bottle is not
/// saved, so it is the one thing on the page that calls; a pale fill with a
/// full heart once it is. While whether it is saved is still being read it
/// shows paler, so the page does not shift when the answer comes.
class _SaveFace extends StatelessWidget {
  const _SaveFace({
    required this.label,
    required this.saved,
    required this.onPressed,
  });

  final String label;
  final bool saved;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    const colour = AppColors.actionSave;
    final ink = saved ? colour : AppColors.textOnPrimary;
    final face = AnimatedContainer(
      duration: AppDurations.fast,
      height: 52,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxl),
      decoration: BoxDecoration(
        color: saved
            ? Color.alphaBlend(
                colour.withValues(alpha: .08),
                AppColors.surfacePrimary,
              )
            : colour,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(
          color: saved ? colour.withValues(alpha: .45) : colour,
        ),
        boxShadow: saved ? null : AppShadows.floatingControl,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          AppIcon(
            saved ? AppIconAsset.heartFill : AppIconAsset.heart,
            size: AppSizes.iconMd,
            color: ink,
          ),
          const SizedBox(width: AppSpacing.s6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.buttonLabel.copyWith(
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
    return Opacity(
      opacity: onPressed == null && !saved ? .6 : 1,
      child: AppPressScale(
        builder: (context, onPressedChanged) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          onTapDown: (_) => onPressedChanged(true),
          onTapUp: (_) => onPressedChanged(false),
          onTapCancel: () => onPressedChanged(false),
          child: face,
        ),
      ),
    );
  }
}
