import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/ids.dart';
import '../../../../widgets/app_button.dart';
import '../../../../widgets/app_dialog.dart';
import '../../data/fit_judgments.dart';
import '../../data/label_text_recognizer.dart';

/// Decisions are scoped to the exact files confirmed in this flow. A retry
/// gets the same ID. A newly picked photo needs its own decision.
class ScanPhotoConsent {
  ScanPhotoConsent(this.source, this.reader);

  final FitJudgmentSource source;
  final Object reader;
  final _ids = Map<XFile, String?>.identity();

  Future<void> ask(BuildContext context, List<XFile> photos) async {
    if (reader is! ScanPhotoEncoder) return;
    final pending = photos.where((photo) => !_ids.containsKey(photo)).toList();
    if (pending.isEmpty) return;
    final accepted = await showAppDialog<bool>(
      context: context,
      builder: (context) => AppDialogBody(
        title: '스캔 사진 보관해도 괜찮을까요?',
        body:
            '서비스 개선에만 쓰고 자동 삭제돼요.\n'
            '동의 없이도 이용하실 수 있어요.',
        actions: [
          AppButton(
            label: '동의 안 함',
            variant: AppButtonVariant.neutral,
            size: AppButtonSize.popup,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          AppButton(
            label: '동의하기',
            size: AppButtonSize.popup,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    for (final photo in pending) {
      _ids[photo] = accepted == true ? createUuidV4() : null;
    }
  }

  Future<ScanPhoto?> encode(XFile photo) async {
    final reader = this.reader;
    final id = _ids[photo];
    if (id == null || reader is! ScanPhotoEncoder) return null;
    try {
      final bytes = await reader
          .scanPhoto(photo.path)
          .timeout(const Duration(seconds: 2));
      if (bytes == null ||
          bytes.isEmpty ||
          bytes.length > ScanPhoto.jpegMaxLength * 3 ~/ 4) {
        return null;
      }
      DateTime? capturedAt;
      if (source != FitJudgmentSource.album) {
        try {
          capturedAt = (await photo.lastModified().timeout(
            const Duration(seconds: 1),
          )).toUtc();
        } catch (_) {
          // The camera may not expose the file time.
        }
      }
      return ScanPhoto(
        id: id,
        source: source,
        capturedAt: capturedAt,
        consentVersion: 'scan-v1',
        jpeg: base64Encode(bytes),
      );
    } catch (_) {
      // Never substitute the original file or interrupt recognition.
      return null;
    }
  }
}
