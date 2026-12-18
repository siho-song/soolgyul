import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:image_picker/image_picker.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_chip.dart';
import '../../../widgets/app_choice_popup.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../friends/data/friends_gateway.dart';
import '../../friends/presentation/widgets/social_ui.dart';
import '../data/nickname_check.dart';
import '../data/profile_edit_words.dart';
import 'nickname_edit_popup.dart';

/// Picks a photo from [source]; null when none was chosen.
typedef ProfilePhotoPicker = Future<Uint8List?> Function(ImageSource source);

/// The picker the app uses: a photo no bigger than 512 square.
Future<Uint8List?> pickProfilePhoto(ImageSource source) async {
  final file = await ImagePicker().pickImage(
    source: source,
    maxWidth: 512,
    maxHeight: 512,
    imageQuality: 85,
  );
  return file?.readAsBytes();
}

/// The profile page: the member's photo, which a tap changes or takes down,
/// and the nickname row that opens the nickname popup, with chips to copy the
/// nickname (so a friend can be told it) and to change it.
class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({
    required this.gateway,
    required this.nickname,
    required this.onSaveNickname,
    this.onCheckNickname,
    this.nicknameChangeableAt,
    this.now = DateTime.now,
    this.photoUrl,
    this.onPhotoChanged,
    this.pick = pickProfilePhoto,
    super.key,
  });

  final FriendsGateway gateway;
  final String nickname;
  final NicknameSaver onSaveNickname;

  /// Asks whether a typed nickname is free; null asks nothing.
  final NicknameChecker? onCheckNickname;

  /// When the nickname can next be changed; null when it can now.
  final DateTime? nicknameChangeableAt;

  /// The time the change day is held against; the clock's by default.
  final DateTime Function() now;
  final String? photoUrl;

  /// Told the photo's new url (null once taken down), so 내 정보 shows it.
  final ValueChanged<String?>? onPhotoChanged;
  final ProfilePhotoPicker pick;

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

enum _PhotoChoice { album, remove }

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  late String? _photoUrl = widget.photoUrl;
  bool _busy = false;

  Future<void> _change() async {
    if (_busy) return;
    final choice = await showAppChoices<_PhotoChoice>(
      context,
      title: ProfileEditWords.photoTitle,
      choices: <AppChoice<_PhotoChoice>>[
        const AppChoice<_PhotoChoice>(
          label: ProfileEditWords.album,
          value: _PhotoChoice.album,
          pillKey: ValueKey<String>('profile-photo-album'),
        ),
        const AppChoice<_PhotoChoice>(
          label: ProfileEditWords.remove,
          value: _PhotoChoice.remove,
          pillKey: ValueKey<String>('profile-photo-remove'),
        ),
      ],
    );
    if (choice == null || !mounted) return;
    if (choice == _PhotoChoice.remove) return _run(_remove, _removeFailed);
    Uint8List? bytes;
    try {
      bytes = await widget.pick(ImageSource.gallery);
    } catch (_) {
      if (mounted) showAppSnackBar(context, ProfileEditWords.uploadFailed);
      return;
    }
    if (bytes == null || !mounted) return;
    await _run(() async => widget.gateway.setPhoto(bytes!), _uploadFailed);
  }

  static const _uploadFailed = ProfileEditWords.uploadFailed;
  static const _removeFailed = ProfileEditWords.removeFailed;

  Future<String?> _remove() async {
    await widget.gateway.removePhoto();
    return null;
  }

  Future<void> _run(Future<String?> Function() work, String failure) async {
    setState(() => _busy = true);
    try {
      final url = await work();
      if (!mounted) return;
      setState(() => _photoUrl = url);
      widget.onPhotoChanged?.call(url);
    } catch (_) {
      if (mounted) showAppSnackBar(context, failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyNickname() async {
    await Clipboard.setData(ClipboardData(text: widget.nickname));
    if (mounted) {
      showAppSnackBar(context, ProfileEditWords.nicknameCopied, success: true);
    }
  }

  void _editNickname() {
    final at = widget.nicknameChangeableAt;
    if (at != null && at.isAfter(widget.now())) {
      showAppSnackBar(context, ProfileEditWords.nicknameBlocked(at.toLocal()));
      return;
    }
    unawaited(
      showNicknameEditPopup(
        context,
        initialNickname: widget.nickname,
        onSave: widget.onSaveNickname,
        onCheck: widget.onCheckNickname,
        changeableAt: () => widget.nicknameChangeableAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenX),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SizedBox(height: AppSpacing.xxl),
          Center(
            child: GestureDetector(
              key: const ValueKey<String>('profile-photo'),
              onTap: _change,
              child: SizedBox(
                width: AppSizes.profileEditAvatar,
                height: AppSizes.profileEditAvatar,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    SocialAvatar(
                      widget.nickname,
                      size: AppSizes.profileEditAvatar,
                      photoUrl: _photoUrl,
                    ),
                    if (_busy)
                      const Positioned.fill(
                        child: Center(
                          child: CircularProgressIndicator(
                            key: ValueKey<String>('profile-photo-busy'),
                          ),
                        ),
                      ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: AppSizes.profileCameraBadge,
                        height: AppSizes.profileCameraBadge,
                        decoration: BoxDecoration(
                          color: AppColors.surfacePrimary,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.borderStrong),
                        ),
                        child: const Center(
                          child: AppIcon(
                            AppIconAsset.camera,
                            size: AppSizes.iconSm,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
          InkWell(
            key: const ValueKey<String>('profile-nickname-edit'),
            onTap: _editNickname,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: AppColors.borderSubtle),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    ProfileEditWords.nicknameRow,
                    style: AppTextStyles.bodyMuted,
                  ),
                  // The nickname and its two chips stand on one centre line.
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          widget.nickname,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodyLarge,
                        ),
                      ),
                      AppChip(
                        key: const ValueKey<String>('profile-nickname-copy'),
                        label: ProfileEditWords.nicknameCopy,
                        size: AppChipSize.compact,
                        tone: AppChipTone.neutral,
                        onPressed: () => unawaited(_copyNickname()),
                      ),
                      const SizedBox(
                        key: ValueKey<String>('profile-nickname-chip-gap'),
                        width: AppSpacing.sm,
                      ),
                      AppChip(
                        key: const ValueKey<String>('profile-nickname-change'),
                        label: ProfileEditWords.nicknameChange,
                        size: AppChipSize.compact,
                        tone: AppChipTone.neutral,
                        onPressed: _editNickname,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(ProfileEditWords.photoNote, style: AppTextStyles.bodyMuted),
        ],
      ),
    );
  }
}
