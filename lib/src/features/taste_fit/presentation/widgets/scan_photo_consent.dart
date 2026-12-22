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
    final details = source == FitJudgmentSource.album
        ? '읽은 글자와 인식 결과'
        : '촬영 시각, 읽은 글자와 인식 결과';
    final accepted = await showAppDialog<bool>(
      context: context,
      builder: (context) => AppDialogBody(
        title: '스캔 사진 ${pending.length}장을 보관해도 될까요?',
        body:
            '인식 오류를 확인하고 개선하기 위해 배경을 포함한 사진 전체를 압축해요. $details와 함께 90일간 보관하며 계정과 연결하지 않아요.\n\n'
            '얼굴이나 결제 정보가 보이면 동의하지 마세요. 동의하지 않아도 스캔할 수 있어요.'
            '${source == FitJudgmentSource.bottle ? '\n미등록 술을 추가하기 위한 라벨 보관은 별도예요.' : ''}',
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
