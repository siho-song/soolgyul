import 'dart:typed_data';

import 'package:kakao_flutter_sdk_share/kakao_flutter_sdk_share.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/errors/error_report.dart';
import '../../data/share_gateway.dart';
import 'story_image.dart';

/// Sends a share card out of the app: its story picture with the link to
/// the bottle. Never throws.
abstract interface class ShareCardSender {
  /// Sends [card] with [link]; whether it was handed on, through KakaoTalk
  /// or the phone's own share sheet.
  Future<bool> send({required ShareCard card, required String link});
}

/// KakaoTalk first: the story picture is uploaded with the share client and
/// sent as a feed message whose image is that upload and whose link is
/// [link]. Without KakaoTalk, or when anything fails, the phone's own share
/// sheet gets the picture and the link as text.
class KakaoShareCardSender implements ShareCardSender {
  const KakaoShareCardSender({required this.buttonTitle});

  /// The words on the message's button.
  final String buttonTitle;

  @override
  Future<bool> send({required ShareCard card, required String link}) async {
    final Uint8List png;
    try {
      png = await buildStoryImage(card);
    } catch (error, stack) {
      reportError(error, stack, where: 'share card picture');
      return false;
    }
    try {
      if (await ShareClient.instance.isKakaoTalkSharingAvailable()) {
        final uploaded = await ShareClient.instance.uploadImage(byteData: png);
        final image = uploaded.infos.original;
        final target = Uri.parse(link);
        final goTo = Link(webUrl: target, mobileWebUrl: target);
        await ShareClient.instance.shareDefault(
          template: FeedTemplate(
            content: Content(
              title: card.name,
              description: card.quote,
              imageUrl: Uri.parse(image.url),
              imageWidth: image.width,
              imageHeight: image.height,
              link: goTo,
            ),
            buttons: <Button>[Button(title: buttonTitle, link: goTo)],
          ),
        );
        return true;
      }
    } catch (error, stack) {
      reportError(error, stack, where: 'kakao share');
    }
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: '${card.name}\n$link',
          files: <XFile>[
            XFile.fromData(
              png,
              mimeType: 'image/png',
              name: 'soolgyul-card.png',
            ),
          ],
        ),
      );
      return true;
    } catch (error, stack) {
      reportError(error, stack, where: 'phone share');
      return false;
    }
  }
}
