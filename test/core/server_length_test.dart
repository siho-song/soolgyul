import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/format/server_length.dart';

TextEditingValue _typed(String text) => TextEditingValue(
  text: text,
  selection: TextSelection.collapsed(offset: text.length),
);

void main() {
  const limit = ServerLengthFormatter(5);

  test('a flag and a heart count as the server counts them', () {
    expect(serverLength('🇰🇷'), 2);
    expect(serverLength('❤️'), 2);
    expect(serverLength('와인'), 2);
  });

  test('a full box takes no more, however short it looks', () {
    final full = _typed('술🇰🇷❤️');
    expect(serverLength(full.text), 5);
    expect(limit.formatEditUpdate(full, _typed('술🇰🇷❤️a')), full);
  });

  test('text pasted past the limit is cut after a whole character', () {
    final cut = limit.formatEditUpdate(_typed(''), _typed('술술🇰🇷🇰🇷'));
    expect(cut.text, '술술🇰🇷');
  });

  test('a syllable still being composed is let be', () {
    const composing = TextEditingValue(
      text: '술술술술술한',
      selection: TextSelection.collapsed(offset: 6),
      composing: TextRange(start: 5, end: 6),
    );
    expect(limit.formatEditUpdate(_typed('술술술술술'), composing), composing);
  });
}
