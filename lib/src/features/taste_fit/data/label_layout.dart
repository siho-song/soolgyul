import '../../../core/contract/api.g.dart';

/// One line the device read off a photo, with where it sits: fractions of
/// the photo's width and height, measured from its top left corner.
class ReadLine {
  const ReadLine({
    required this.text,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    this.confidence = 1,
  });

  final String text;
  final double left;
  final double top;
  final double width;
  final double height;

  /// How sure the reader was of the text, 0 to 1.
  final double confidence;

  double get right => left + width;
  double get bottom => top + height;

  /// The line as the server is sent it: its text cut to the contract's
  /// length, which no label line reaches.
  LabelLine toWire() => LabelLine(
    text: text.length > LabelLine.textMaxLength
        ? text.substring(0, LabelLine.textMaxLength)
        : text,
    left: left,
    top: top,
    width: width,
    height: height,
    confidence: confidence.clamp(
      LabelLine.confidenceMin,
      LabelLine.confidenceMax,
    ),
  );

  /// A line as the label channel sends it: `text`, `left`, `top`, `width`,
  /// `height` and `confidence`. `null` for anything else.
  static ReadLine? fromChannel(Object? value) {
    if (value is! Map) return null;
    final text = value['text'];
    final left = value['left'];
    final top = value['top'];
    final width = value['width'];
    final height = value['height'];
    final confidence = value['confidence'];
    if (text is! String ||
        left is! num ||
        top is! num ||
        width is! num ||
        height is! num) {
      return null;
    }
    return ReadLine(
      text: text,
      left: left.toDouble(),
      top: top.toDouble(),
      width: width.toDouble(),
      height: height.toDouble(),
      confidence: confidence is num ? confidence.toDouble() : 1,
    );
  }
}
