import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../../core/contract/api.g.dart';
import 'support_inquiry_gateway.dart';

/// An inquiry through the contract: each photo is uploaded where
/// getSupportPhotoUpload says, then submitSupportInquiry sends the text with
/// the photos it named.
class ContractSupportInquiryGateway implements SupportInquiryGateway {
  const ContractSupportInquiryGateway(
    this._api,
    this._upload, {
    required this.account,
  });
  final SoolgyulApi _api;
  final ApiUpload _upload;

  /// The signed-in member's id; null for a visitor.
  final String? Function() account;
  static const maxImageBytes = 10 * 1024 * 1024;

  @override
  Future<void> submit(SupportInquiryDraft draft) async {
    final userId = account();
    if (userId == null) {
      throw const SupportInquiryException('로그인 후 문의를 보내 주세요.');
    }
    final type = SupportInquiryDraft.typeKeys[draft.type];
    if (type == null ||
        draft.images.length >
            SoolgyulApi.submitSupportInquiryAttachmentPathsMaxItems ||
        draft.content.trim().isEmpty ||
        draft.content.trim().runes.length >
            SoolgyulApi.submitSupportInquiryContentMaxLength ||
        draft.email.trim().length >
            SoolgyulApi.submitSupportInquiryReplyEmailMaxLength ||
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(draft.email.trim()) ||
        !RegExp(
          r'^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$',
        ).hasMatch(draft.id)) {
      throw const SupportInquiryException('입력한 문의 내용을 다시 확인해 주세요.');
    }
    try {
      final photos = <String>[];
      // Upload one at a time so five large photos do not fill memory at once.
      for (var index = 0; index < draft.images.length; index++) {
        final image = draft.images[index];
        if (await image.length() > maxImageBytes) {
          throw const SupportInquiryException('첨부 이미지는 장당 10MB 이하만 가능해요.');
        }
        final bytes = await image.readAsBytes();
        if (bytes.isEmpty || bytes.length > maxImageBytes) {
          throw const SupportInquiryException('첨부 이미지의 용량이나 형식을 확인해 주세요.');
        }
        final format = _imageFormat(bytes);
        final target = await _api.getSupportPhotoUpload(
          inquiryId: draft.id,
          index: index,
          sha256: sha256.convert(bytes).toString(),
          format: format.wire,
        );
        await _upload(target.uploadUrl, bytes, contentType: format.mime);
        photos.add(target.photo);
      }
      final sent = await _api.submitSupportInquiry(
        id: draft.id,
        inquiryType: type,
        replyEmail: draft.email.trim(),
        content: draft.content.trim(),
        attachmentPaths: photos,
      );
      if (sent != draft.id || account() != userId) {
        throw const SupportInquiryException('접수 결과를 확인하지 못했어요. 다시 시도해 주세요.');
      }
    } on SupportInquiryException {
      rethrow;
    } catch (error) {
      if (account() != userId) {
        throw const SupportInquiryException('로그인 상태가 변경됐어요. 다시 시도해 주세요.');
      }
      if (error is ApiFailure &&
          error.code == FailureCode.inquiryRateLimited.wire) {
        throw const SupportInquiryException(
          '짧은 시간에 문의가 여러 번 접수됐어요. 잠시 후 다시 시도해 주세요.',
        );
      }
      // Nothing uploaded is removed on an unclear failure: the inquiry may
      // have been kept. The same id and photos make a retry safe.
      throw SupportInquiryException(
        '문의를 보내지 못했어요. 작성한 내용은 보관되니 다시 시도해 주세요.',
        cause: error is ApiFailure ? null : error,
      );
    }
  }
}

({SupportPhotoFormat wire, String mime}) _imageFormat(Uint8List bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff) {
    return (wire: SupportPhotoFormat.jpg, mime: 'image/jpeg');
  }
  const png = [137, 80, 78, 71, 13, 10, 26, 10];
  if (bytes.length >= 8 &&
      List.generate(8, (i) => bytes[i] == png[i]).every((v) => v)) {
    return (wire: SupportPhotoFormat.png, mime: 'image/png');
  }
  if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.take(4)) == 'RIFF' &&
      String.fromCharCodes(bytes.skip(8).take(4)) == 'WEBP') {
    return (wire: SupportPhotoFormat.webp, mime: 'image/webp');
  }
  throw const SupportInquiryException('JPG, PNG, WebP 이미지만 첨부할 수 있어요.');
}
