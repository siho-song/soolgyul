import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_input_popup.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_text_field.dart';
import '../data/nickname_check.dart';
import '../data/nickname_rule.dart';
import '../data/profile_edit_words.dart';

/// Saves the nickname: true once saved. A save that failed gives false, or
/// throws what it failed with so the popup can say why.
typedef NicknameSaver = Future<bool> Function(String nickname);

/// Opens the nickname popup over 내 정보, just over the keyboard. 저장
/// closes it only after the save went through; a failed save keeps it open
/// with the message under the field. A name with a Hangul consonant or
/// vowel standing alone is not saved: a notice over the popup says so. A
/// name someone else has is told under the field, as it is typed ([onCheck])
/// or when the save is refused. 취소 closes it as it is.
Future<void> showNicknameEditPopup(
  BuildContext context, {
  required String initialNickname,
  required NicknameSaver onSave,
  NicknameChecker? onCheck,
  DateTime? Function()? changeableAt,
}) => showAppInputPopup<void>(
  context: context,
  builder: (context) => NicknameEditPopup(
    initialNickname: initialNickname,
    onSave: onSave,
    onCheck: onCheck,
    changeableAt: changeableAt,
  ),
);

class NicknameEditPopup extends StatefulWidget {
  const NicknameEditPopup({
    required this.initialNickname,
    required this.onSave,
    this.onCheck,
    this.changeableAt,
    super.key,
  });

  final String initialNickname;
  final NicknameSaver onSave;

  /// Asks whether a typed name is free; null asks nothing.
  final NicknameChecker? onCheck;

  /// When the nickname can next be changed, asked when the server says it
  /// is too soon; null when not known.
  final DateTime? Function()? changeableAt;

  @override
  State<NicknameEditPopup> createState() => _NicknameEditPopupState();
}

class _NicknameEditPopupState extends State<NicknameEditPopup> {
  static const _nicknameMinLength = 2;
  static const _nicknameMaxLength = 12;

  late final _controller = TextEditingController(text: widget.initialNickname);
  late final _taken = NicknameTakenCheck(
    check: widget.onCheck,
    onChanged: () {
      if (mounted) setState(() {});
    },
  );
  bool _saving = false;
  static const _saveFailure = '저장하지 못했어요. 잠시 후 다시 시도해 주세요.';

  bool _saveFailed = false;

  /// 완료 was pressed over a name a vowel's dot was left in.
  bool _dotRefused = false;

  /// What the save failed with, when it said.
  Object? _saveError;

  @override
  void dispose() {
    _taken.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// Whether the name can be saved: two to twelve of a nickname's letters.
  /// The field takes no more than twelve and nothing but those letters, so
  /// a name that cannot be saved is only one too short, or one a dot of a
  /// vowel still being typed is in; 저장 is off for it, with nothing said.
  bool get _usable {
    final nickname = _controller.text;
    return nickname.runes.length >= _nicknameMinLength &&
        nicknamePattern.hasMatch(nickname) &&
        !_taken.isTaken(nickname);
  }

  /// The line under the field, shown only for what the field cannot keep
  /// from happening: a save that did not go through, or 완료 pressed on the
  /// keyboard over a name a vowel's dot was left in.
  String? get _feedback => _taken.isTaken(_controller.text)
      ? nicknameTakenNotice
      : _saveFailed
      ? failureLine(_saveError, _saveFailure)
      : _dotRefused
      ? '한글, 영문, 숫자만 사용할 수 있어요.'
      : null;

  /// The name it already has is nothing to save.
  bool get _canSave =>
      _usable && !_saving && _controller.text != widget.initialNickname;

  void _handleChanged(String value) {
    setState(() {
      _saveFailed = false;
      _dotRefused = false;
    });
    _taken.typed(value);
  }

  /// 완료 on the keyboard: saves a usable name. One left with a dot is told
  /// why it is not taken; one too short is left as it is.
  void _submitFromKeyboard() {
    if (_canSave) {
      _save();
    } else if (_controller.text.contains(nicknameBeingTyped)) {
      setState(() => _dotRefused = true);
    }
  }

  /// How far the popup's top edge is from the screen's bottom, so a notice
  /// can rest on it, clear of the keyboard under the popup.
  double get _popupHeight {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return 0;
    return MediaQuery.sizeOf(context).height -
        box.localToGlobal(Offset.zero).dy;
  }

  Future<void> _save() async {
    if (!_canSave) return;
    // A name with a consonant or vowel standing alone is not sent; the
    // notice says why, over the popup.
    if (_controller.text.contains(nicknameLooseJamo)) {
      showAppNoticeOnTop(
        context,
        nicknameLooseJamoNotice,
        liftBy: _popupHeight,
      );
      return;
    }
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    // Found now: a popup closed while its save runs has no context left.
    final messenger = ScaffoldMessenger.maybeOf(context);
    var saved = false;
    Object? failure;
    try {
      saved = await widget.onSave(_controller.text);
    } catch (error) {
      failure = error;
    }
    if (!mounted) {
      // The popup was closed meanwhile and cannot say that the save did
      // not go through: the page under it does.
      if (!saved) {
        messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(appSnackBar(failureLine(failure, _saveFailure)));
      }
      return;
    }
    if (saved) {
      Navigator.of(context).pop();
      return;
    }
    if (isNicknameChangeTooSoon(failure)) {
      final at = widget.changeableAt?.call();
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pop();
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          appSnackBar(ProfileEditWords.nicknameBlocked(at?.toLocal())),
        );
      return;
    }
    if (isNicknameTaken(failure)) _taken.markTaken(_controller.text);
    setState(() {
      _saving = false;
      _saveFailed = true;
      _saveError = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final feedback = _feedback;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xxl,
        AppSpacing.xl,
        AppSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text('닉네임 변경', style: AppTextStyles.popupTitle),
          const SizedBox(height: AppSpacing.xs),
          const Text(
            ProfileEditWords.nicknameLimit,
            key: ValueKey<String>('profile-nickname-limit'),
            style: AppTextStyles.bodyMuted,
          ),
          const SizedBox(height: AppSpacing.lg),
          // More than twelve letters are not taken, so no count is shown.
          AppTextField(
            key: const ValueKey<String>('profile-nickname-field'),
            controller: _controller,
            autofocus: true,
            hintText: '닉네임을 입력해 주세요',
            maxLength: _nicknameMaxLength,
            size: AppTextFieldSize.small,
            radius: AppRadii.listPhoto,
            verticalPadding: AppSpacing.s14,
            fillColor: AppColors.surfaceSoft,
            borderColor: AppColors.actionPrimary,
            focusedColor: AppColors.actionPrimary,
            textStyle: AppTextStyles.socialName,
            hasError: _saveFailed || _taken.isTaken(_controller.text),
            textInputAction: TextInputAction.done,
            inputFormatters: <TextInputFormatter>[
              nicknameInput,
              LengthLimitingTextInputFormatter(_nicknameMaxLength),
            ],
            onChanged: _handleChanged,
            onFieldSubmitted: (_) => _submitFromKeyboard(),
          ),
          // No line while there is nothing to say; one that comes pushes
          // the popup's top up smoothly, the buttons staying where they are.
          AnimatedSize(
            duration: AppDurations.fast,
            alignment: Alignment.topCenter,
            child: feedback == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.sm),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        feedback,
                        key: const ValueKey<String>(
                          'profile-nickname-feedback',
                        ),
                        style: AppTextStyles.body.copyWith(
                          color: AppColors.statusError,
                        ),
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: <Widget>[
              Expanded(
                child: AppButton(
                  key: const ValueKey<String>('profile-nickname-cancel'),
                  label: '취소',
                  variant: AppButtonVariant.sand,
                  size: AppButtonSize.popupRound,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: AppButton(
                  key: const ValueKey<String>('profile-save-button'),
                  label: '저장',
                  onPressed: _canSave ? _save : null,
                  isLoading: _saving,
                  variant: AppButtonVariant.accent,
                  size: AppButtonSize.popupRound,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
