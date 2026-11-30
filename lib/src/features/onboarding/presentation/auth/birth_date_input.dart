import 'package:flutter/services.dart';

/// The birth date as it is typed: six digits, year, month and day of two
/// each, drawn with dots between them as they come (971002 reads
/// 97.10.02). Anything but a digit is not let in.
final birthDateInput = TextInputFormatter.withFunction((_, typed) {
  final digits = typed.text.replaceAll(RegExp(r'\D'), '');
  final kept = digits.length > 6 ? digits.substring(0, 6) : digits;
  final text = [
    for (var start = 0; start < kept.length; start += 2)
      kept.substring(start, start + 2 > kept.length ? kept.length : start + 2),
  ].join('.');
  return TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );
});

/// [date] as the field draws it: 97.10.02.
String birthDateText(DateTime date) => [
  date.year % 100,
  date.month,
  date.day,
].map((part) => '$part'.padLeft(2, '0')).join('.');

/// The date [text] names once all six digits are in; null before, and for
/// one that is no day of the calendar (97.13.40). A two-digit year up to
/// this year's is of this century (05 → 2005), a later one of the last
/// (97 → 1997).
DateTime? birthDateOfText(String text, {DateTime? now}) {
  final digits = text.replaceAll('.', '');
  if (digits.length != 6) return null;
  final yy = int.parse(digits.substring(0, 2));
  final month = int.parse(digits.substring(2, 4));
  final day = int.parse(digits.substring(4, 6));
  final thisYear = (now ?? DateTime.now()).year;
  final year = yy <= thisYear % 100 ? 2000 + yy : 1900 + yy;
  final date = DateTime(year, month, day);
  return date.year == year && date.month == month && date.day == day
      ? date
      : null;
}
