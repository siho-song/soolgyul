import 'package:characters/characters.dart';
import 'package:flutter/services.dart';

/// How many characters the server counts in [text]: one for each code
/// point, so a flag or ❤️, one character on screen, counts two.
int serverLength(String text) => text.runes.length;

/// Keeps a box within [max] characters as the server counts them
/// ([serverLength]), where the box's own limit counts what shows on screen.
/// A full box takes nothing more; text pasted past the limit is cut after
/// the last whole character that fits. A word still being composed (a
/// Korean syllable) is let be until it is done.
class ServerLengthFormatter extends TextInputFormatter {
  const ServerLengthFormatter(this.max);

  final int max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (serverLength(newValue.text) <= max || newValue.composing.isValid) {
      return newValue;
    }
    if (serverLength(oldValue.text) >= max) return oldValue;
    final kept = StringBuffer();
    var length = 0;
    for (final character in newValue.text.characters) {
      length += serverLength(character);
      if (length > max) break;
      kept.write(character);
    }
    final text = kept.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
