import 'dart:typed_data';
import 'dart:ui' as ui;

/// [bytes] drawn again as a PNG of the picture alone. A profile photo opens
/// for anyone who has its address, so what the camera wrote beside the
/// picture (where and when it was taken, the phone) is left behind. The
/// picture stands the way the camera recorded it.
Future<Uint8List> pictureOnly(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  codec.dispose();
  final image = frame.image;
  try {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    return png!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
