import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/contract/api.g.dart' show PhotoVector;
import 'package:soolgyul/src/features/taste_fit/data/label_text_recognizer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('soolgyul/label-ocr');
  const reader = PlatformLabelTextRecognizer();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('the bottle as the phone\'s picture model read it comes as the model\'s '
      'name and its numbers in base64', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return <String, Object?>{
        'model': 'siglip2-base-patch16-224',
        'values': Uint8List(768 * 4),
      };
    });

    final read = await reader.bottleVector(
      '/photos/label.jpg',
      const BottleBox(left: 0.1, top: 0.2, right: 0.6, bottom: 0.9),
    );

    expect(read?.model, 'siglip2-base-patch16-224');
    expect(read?.values, 'A' * PhotoVector.valuesMaxLength);
    expect(calls.single.method, 'bottleVector');
    expect(calls.single.arguments, <String, Object?>{
      'path': '/photos/label.jpg',
      'left': 0.1,
      'top': 0.2,
      'right': 0.6,
      'bottom': 0.9,
    });
  });

  test('a phone that read none, read some other length or has no picture '
      'model gives no reading', () async {
    Object? answer;
    messenger.setMockMethodCallHandler(channel, (call) async => answer);
    expect(await reader.bottleVector('/photos/label.jpg'), isNull);

    answer = <String, Object?>{
      'model': 'siglip2-base-patch16-224',
      'values': Uint8List(512 * 4),
    };
    expect(await reader.bottleVector('/photos/label.jpg'), isNull);

    messenger.setMockMethodCallHandler(
      channel,
      (call) async => throw PlatformException(code: 'vector_failed'),
    );
    expect(await reader.bottleVector('/photos/label.jpg'), isNull);

    // No handler at all: the platform has no such method.
    messenger.setMockMethodCallHandler(channel, null);
    expect(await reader.bottleVector('/photos/label.jpg'), isNull);
  });
}
