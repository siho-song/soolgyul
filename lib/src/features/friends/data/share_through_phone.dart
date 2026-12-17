import 'package:share_plus/share_plus.dart';

/// Hands [text] to the phone's share sheet.
Future<void> shareThroughPhone(String text) async {
  await SharePlus.instance.share(ShareParams(text: text));
}
