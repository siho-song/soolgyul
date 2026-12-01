import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/taste_fit/data/label_layout.dart';

void main() {
  test('a channel line needs its text and box', () {
    final line = ReadLine.fromChannel(<Object?, Object?>{
      'text': 'HAHN',
      'left': 0.1,
      'top': 0.2,
      'width': 0.3,
      'height': 0.05,
      'confidence': 0.5,
    });
    expect(line?.text, 'HAHN');
    expect(line?.bottom, closeTo(0.25, 1e-9));
    expect(line?.confidence, 0.5);
    expect(ReadLine.fromChannel(<Object?, Object?>{'text': 'HAHN'}), isNull);
    expect(ReadLine.fromChannel('HAHN'), isNull);
  });

  test('a line goes to the server as the contract has it', () {
    final wire = ReadLine(
      text: 'HAHN' * 300,
      left: 0.1,
      top: 0.2,
      width: 0.3,
      height: 0.05,
      confidence: 1.2,
    ).toWire();
    expect(wire.text, hasLength(1000));
    expect(wire.confidence, 1);
    expect(wire.toJson().keys, <String>[
      'text',
      'left',
      'top',
      'width',
      'height',
      'confidence',
    ]);
  });
}
