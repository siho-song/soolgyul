import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../navigation/app_route.dart';
import '../../../../navigation/saved_list_link.dart';
import '../../../../widgets/app_snack_bar.dart';
import '../../../../widgets/app_top_bar.dart';
import '../../data/saved_drinks_gateway.dart';

/// The heart at the right end of a bottle's fit page: filled while the
/// bottle is among 저장한 술.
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
    return AppTopBarIconAction(
      key: const ValueKey<String>('taste-fit-save-button'),
      icon: saved ? AppIconAsset.heartFill : AppIconAsset.heart,
      color: saved ? AppColors.actionPrimary : AppColors.textPrimary,
      onPressed: _busy
          ? null
          : _loadFailed
          ? _loadAndSave
          : _toggle,
      tooltip: _loadFailed
          ? '저장 상태 다시 확인'
          : _saved == null
          ? '저장 여부 확인 중'
          : saved
          ? '저장한 술에서 빼기'
          : '저장한 술에 담기',
    );
  }
}
