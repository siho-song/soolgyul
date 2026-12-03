import 'dart:async';

import '../../../widgets/app_button.dart';
import '../../../widgets/app_picker_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../navigation/app_router.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/app_surface.dart';
import '../../../widgets/app_text_field.dart';
import '../data/support_inquiry_gateway.dart';
import 'widgets/support_inquiry_widgets.dart';
import '../../../core/ids.dart';
import '../../../core/kept_draft.dart';
import '../../../widgets/app_snack_bar.dart';

typedef SupportInquiryImagePicker = Future<List<XFile>> Function();

class SupportInquiryScreen extends StatefulWidget {
  const SupportInquiryScreen({
    this.pickImages,
    this.onSubmitted,
    this.gateway,
    this.kept,
    super.key,
  });

  final SupportInquiryImagePicker? pickImages;
  final ValueChanged<SupportInquiryDraft>? onSubmitted;
  final SupportInquiryGateway? gateway;

  /// Where what is being written waits on the phone until it is sent or
  /// left with 나가기: the app closed meanwhile, the page opens on it again,
  /// the photos too while the phone still has them. Null keeps nothing.
  final KeptDraft? kept;

  @override
  State<SupportInquiryScreen> createState() => _SupportInquiryScreenState();
}

class _SupportInquiryScreenState extends State<SupportInquiryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _contentController = TextEditingController();
  final _emailFocus = FocusNode();
  final _contentFocus = FocusNode();
  final _sendBarKey = GlobalKey();
  final _imagePicker = ImagePicker();
  AppRouter? _router;

  String _inquiryType = '시스템 오류 및 버그';
  List<XFile> _images = [];
  String? _submissionId;
  bool _sending = false;
  bool _isPickingImages = false;

  /// Something would be lost by leaving now: what was written or attached
  /// and not sent. An inquiry on its way is not: it goes on being sent, and
  /// the page left for tells how it went. The email alone is not asked
  /// about; it stays after a send for the next inquiry.
  bool get _hasUnsentWork =>
      !_sending &&
      (_images.isNotEmpty || _contentController.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    unawaited(_resume());
  }

  /// Puts back what the phone kept, unless something was written already.
  Future<void> _resume() async {
    final kept = await widget.kept?.read();
    if (!mounted || kept is! Map) return;
    final paths = kept['images'];
    final images = <XFile>[
      if (paths is List)
        for (final path in paths.whereType<String>())
          if (await _stillThere(path)) XFile(path),
    ];
    if (!mounted || _touched) return;
    final type = kept['type'];
    final email = kept['email'];
    final content = kept['content'];
    final id = kept['id'];
    setState(() {
      // An inquiry on its way when the app closed goes again as itself.
      if (id is String) _submissionId = id;
      if (type is String && SupportInquiryDraft.typeKeys.containsKey(type)) {
        _inquiryType = type;
      }
      if (email is String) _emailController.text = email;
      if (content is String) _contentController.text = content;
      _images = images.take(InquiryAttachments.max).toList();
    });
  }

  /// Whether a photo attached before is still where the phone put it.
  static Future<bool> _stillThere(String path) async {
    try {
      await XFile(path).length();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Whether anything was written or attached since the page opened.
  bool _touched = false;

  /// Keeps what is written on the phone as it changes; nothing written
  /// keeps nothing.
  void _keep() {
    _touched = true;
    final kept = widget.kept;
    if (kept == null) return;
    final email = _emailController.text;
    final content = _contentController.text;
    if (email.trim().isEmpty && content.trim().isEmpty && _images.isEmpty) {
      return kept.forget();
    }
    kept.keep(<String, Object?>{
      'type': _inquiryType,
      'email': email,
      'content': content,
      'images': <String>[for (final image in _images) image.path],
      'id': ?_submissionId,
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The header's back and the system back ask here first.
    final router = AppRouterScope.maybeOf(context);
    if (router == _router) return;
    _stopGuardingLeave();
    _router = router?..leaveGuard = _mayLeave;
  }

  void _stopGuardingLeave() {
    if (_router?.leaveGuard == _mayLeave) _router?.leaveGuard = null;
  }

  @override
  void dispose() {
    _stopGuardingLeave();
    _emailController.dispose();
    _contentController.dispose();
    _emailFocus.dispose();
    _contentFocus.dispose();
    super.dispose();
  }

  /// Whether the page may be left: at once with nothing to lose, otherwise
  /// only when the reader says so.
  Future<bool> _mayLeave() async {
    if (!mounted || !_hasUnsentWork) {
      _forgetKept();
      return true;
    }
    final leave = await showAppDialog<bool>(
      context: context,
      builder: (context) => const _LeaveInquiryDialog(),
    );
    if (leave ?? false) _forgetKept();
    return leave ?? false;
  }

  /// The page is left on purpose: what was written is not kept for later.
  /// An inquiry on its way forgets it once sent.
  void _forgetKept() {
    if (!_sending) widget.kept?.forget();
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    // A swipe back cannot ask, so it is off while there is something to lose.
    canPop: !_hasUnsentWork,
    child: _form(),
  );

  // The send button stays at the bottom of the screen, under the part that
  // scrolls: error lines or the keyboard never push it out of sight.
  Widget _form() => Column(
    children: <Widget>[
      Expanded(child: _fields()),
      Padding(
        key: _sendBarKey,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenX,
          AppSpacing.sm,
          AppSpacing.screenX,
          AppSpacing.lg,
        ),
        child: AppButton(
          key: const ValueKey<String>('support-inquiry-submit'),
          label: '문의 접수하기',
          size: AppButtonSize.prominent,
          isLoading: _sending,
          onPressed: _isPickingImages ? null : _submit,
        ),
      ),
    ],
  );

  Widget _fields() => SingleChildScrollView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.screenX,
      AppSpacing.xs,
      AppSpacing.screenX,
      AppSpacing.lg,
    ),
    child: Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text(
            '문의 유형을 고르고 내용을 작성해 주세요.\n답변은 남겨 주신 이메일로 보내 드릴게요.',
            style: AppTextStyles.detail,
          ),
          const SizedBox(height: AppSpacing.xxl),
          AppSection(
            key: const ValueKey<String>('support-inquiry-form'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const InquiryFieldLabel('문의 유형'),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  key: const ValueKey<String>('support-inquiry-type'),
                  initialValue: _inquiryType,
                  dropdownColor: AppColors.surfacePrimary,
                  isExpanded: true,
                  decoration: appPickerDecoration(),
                  icon: appPickerArrow,
                  style: AppTextStyles.supportFieldText,
                  items: SupportInquiryDraft.typeKeys.keys.map((value) {
                    return DropdownMenuItem<String>(
                      value: value,
                      child: Text(value),
                    );
                  }).toList(),
                  onChanged: _sending
                      ? null
                      : (value) {
                          if (value != null) {
                            setState(() {
                              _inquiryType = value;
                              _submissionId = null;
                            });
                            _keep();
                          }
                        },
                ),
                const SizedBox(height: AppSpacing.xxl),
                const InquiryFieldLabel('답변받을 이메일'),
                const SizedBox(height: AppSpacing.sm),
                AppTextField(
                  key: const ValueKey<String>('support-inquiry-email'),
                  controller: _emailController,
                  focusNode: _emailFocus,
                  scrollPadding: _errorLineRoom,
                  enabled: !_sending,
                  maxLength: 254,
                  onChanged: (_) {
                    _submissionId = null;
                    _keep();
                  },
                  hintText: '답변받을 이메일을 입력해 주세요.',
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  size: AppTextFieldSize.compact,
                  textStyle: AppTextStyles.supportFieldText,
                  hintStyle: AppTextStyles.supportFieldHint,
                  validator: validateInquiryEmail,
                ),
                const SizedBox(height: AppSpacing.xxl),
                const InquiryFieldLabel('문의 내용'),
                const SizedBox(height: AppSpacing.sm),
                SizedBox(
                  height: _contentBoxHeight,
                  child: AppTextField(
                    key: const ValueKey<String>('support-inquiry-content'),
                    controller: _contentController,
                    focusNode: _contentFocus,
                    // The error line is at the bottom of the box.
                    scrollPadding: _contentBoxRoom,
                    enabled: !_sending,
                    hintText: '겪으신 상황이나 전하고 싶은 의견을 자세히 남겨 주세요.',
                    // Counted as the server counts it, as the count under
                    // the box is.
                    inputFormatters: const <TextInputFormatter>[
                      CodePointLimit(1000),
                    ],
                    maxLines: null,
                    expands: true,
                    size: AppTextFieldSize.compact,
                    textStyle: AppTextStyles.supportFieldText,
                    hintStyle: AppTextStyles.supportFieldHint,
                    textAlignVertical: TextAlignVertical.top,
                    validator: validateInquiryContent,
                    onChanged: (_) {
                      setState(() => _submissionId = null);
                      _keep();
                    },
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${_contentController.text.runes.length}/1000',
                  textAlign: TextAlign.end,
                  style: AppTextStyles.caption,
                ),
                const SizedBox(height: AppSpacing.xxl),
                InquiryAttachments(
                  images: _images,
                  picking: _isPickingImages,
                  onPick: _isPickingImages || _sending ? null : _pickImages,
                  onRemove: _sending || _isPickingImages
                      ? null
                      : (index) {
                          setState(() {
                            _images = [..._images]..removeAt(index);
                            _submissionId = null;
                          });
                          _keep();
                        },
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  /// A notice over the send button, which it would otherwise cover while a
  /// failed inquiry waits to be sent again.
  void _notify(String message, {bool success = false}) => showAppSnackBar(
    context,
    message,
    success: success,
    liftBy: _sendBarKey.currentContext?.size?.height ?? 0,
  );

  Future<void> _pickImages() async {
    setState(() => _isPickingImages = true);
    try {
      final room = InquiryAttachments.max - _images.length;
      final images =
          await (widget.pickImages?.call() ?? _pickFromGallery(room));
      if (mounted && images.isNotEmpty) {
        // A second pick adds to the photos already attached.
        setState(() {
          _images = [
            ..._images,
            ...images,
          ].take(InquiryAttachments.max).toList();
          _submissionId = null;
        });
        _keep();
      }
    } on PlatformException {
      if (mounted) {
        _notify('이미지를 불러오지 못했어요. 다시 시도해 주세요.');
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingImages = false);
      }
    }
  }

  /// The gallery, asked for no more photos than there is room for; the
  /// picker takes a limit of two or more, so one place left picks one.
  Future<List<XFile>> _pickFromGallery(int room) async {
    if (room > 1) {
      return _imagePicker.pickMultiImage(
        maxWidth: 1920,
        imageQuality: 88,
        limit: room,
      );
    }
    final image = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1920,
      imageQuality: 88,
    );
    return image == null ? const [] : [image];
  }

  Future<void> _submit() async {
    if (_sending || _isPickingImages) return;
    if (!(_formKey.currentState?.validate() ?? false)) {
      // The cursor goes to the first field with an error; a field that
      // takes the cursor scrolls into view, with its error line.
      (validateInquiryEmail(_emailController.text) != null
              ? _emailFocus
              : _contentFocus)
          .requestFocus();
      return;
    }
    final draft = SupportInquiryDraft(
      id: _submissionId ??= createUuidV4(),
      type: _inquiryType,
      email: _emailController.text.trim(),
      content: _contentController.text.trim(),
      images: _images,
    );
    setState(() => _sending = true);
    _keep();
    // Found now: the page may be left while the inquiry is on its way, and
    // then the page under it tells how the send went.
    final messenger = ScaffoldMessenger.maybeOf(context);
    final gateway = widget.gateway;
    final onSubmitted = widget.onSubmitted;
    void tell(String message, {bool success = false}) {
      if (mounted) return _notify(message, success: success);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(appSnackBar(message, success: success));
    }

    try {
      if (gateway == null) {
        throw const SupportInquiryException('네트워크 연결을 확인하고 다시 시도해 주세요.');
      }
      await gateway.submit(draft);
      widget.kept?.forget();
      if (mounted) {
        setState(() {
          _contentController.clear();
          _images = [];
          _submissionId = null;
        });
      }
      tell('소중한 문의가 접수됐어요. 확인 후 이메일로 답변해 드릴게요.', success: true);
      onSubmitted?.call(draft);
    } catch (error) {
      tell(
        failureLine(
          error,
          error is SupportInquiryException
              ? error.message
              : '문의를 보내지 못했어요. 다시 시도해 주세요.',
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }
}

const _contentBoxHeight = 136.0;

/// The room kept around the cursor of a field that scrolls into view: its
/// label above, and below the error line under it.
const _errorLineRoom = EdgeInsets.fromLTRB(20, 48, 20, 56);
const _contentBoxRoom = EdgeInsets.fromLTRB(20, 48, 20, _contentBoxHeight);

/// Asks before a written inquiry is left behind.
class _LeaveInquiryDialog extends StatelessWidget {
  const _LeaveInquiryDialog();

  @override
  Widget build(BuildContext context) => AppDialogBody(
    title: '작성 중인 문의를 지우고 나갈까요?',
    body: '나가시면 작성한 내용이 사라져요.',
    actions: <Widget>[
      AppButton(
        key: const ValueKey<String>('support-inquiry-stay'),
        label: '취소',
        variant: AppButtonVariant.neutral,
        size: AppButtonSize.popup,
        onPressed: () => Navigator.of(context).pop(false),
      ),
      AppButton(
        key: const ValueKey<String>('support-inquiry-leave'),
        label: '나가기',
        size: AppButtonSize.popup,
        onPressed: () => Navigator.of(context).pop(true),
      ),
    ],
  );
}
