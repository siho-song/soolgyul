import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/friends/data/profile_photo_bytes.dart';

/// An 8x4 JPEG whose camera notes say where it was taken (made-up GPS), carry
/// the words SOOLGYUL-GPS-MARK and turn it a quarter right (orientation 6).
final _cameraPhoto = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/4QCyRXhpZgAATU0AKgAAAAgAAwEOAAIAAAASAAAAMg'
  'ESAAMAAAABAAYAAIglAAQAAAABAAAARAAAAABTT09MR1lVTC1HUFMtTUFSSwAABAABAAIA'
  'AAACTgAAAAACAAUAAAADAAAAegADAAIAAAACRQAAAAAEAAUAAAADAAAAkgAAAAAAAAAlAA'
  'AAAQAAACEAAAABAAAAAAAAAAEAAAB+AAAAAQAAADoAAAABAAAAAAAAAAH/2wBDAAMCAgMC'
  'AgMDAwMEAwMEBQgFBQQEBQoHBwYIDAoMDAsKCwsNDhIQDQ4RDgsLEBYQERMUFRUVDA8XGB'
  'YUGBIUFRT/2wBDAQMEBAUEBQkFBQkUDQsNFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQU'
  'FBQUFBQUFBQUFBQUFBQUFBQUFBQUFBT/wAARCAAEAAgDASIAAhEBAxEB/8QAHwAAAQUBAQ'
  'EBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIh'
  'MUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRk'
  'dISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ip'
  'qrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHw'
  'EAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAEC'
  'AxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nz'
  'g5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJma'
  'oqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+P'
  'n6/9oADAMBAAIRAxEAPwDwKiiivzI/uM//2Q==',
);

bool _has(Uint8List bytes, String text) =>
    latin1.decode(bytes, allowInvalid: true).contains(text);

void main() {
  testWidgets('a profile photo goes up as the picture alone, standing as the '
      'camera recorded it', (tester) async {
    expect(_has(_cameraPhoto, 'SOOLGYUL-GPS-MARK'), isTrue);
    final png = (await tester.runAsync(() => pictureOnly(_cameraPhoto)))!;
    expect(png.sublist(0, 4), <int>[0x89, 0x50, 0x4e, 0x47]);
    expect(_has(png, 'SOOLGYUL-GPS-MARK'), isFalse);
    expect(_has(png, 'Exif'), isFalse);
    expect(_has(png, 'eXIf'), isFalse);
    final size = (await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(png);
      final image = (await codec.getNextFrame()).image;
      return (image.width, image.height);
    }))!;
    expect(size, (4, 8));
  });
}
