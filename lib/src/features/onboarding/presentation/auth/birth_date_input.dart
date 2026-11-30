import 'package:flutter/services.dart';

/// The birth date as it is typed: six digits, year, month and day of two
/// each, drawn with dots between them as they come (971002 reads
/// 97.10.02). Anything but a digit is not let in, nor a digit that leaves
/// no month or day to come: 13 as the month, 32 as the day, 30 in February
/// (the field keeps what it had).
final birthDateInput = TextInputFormatter.withFunction((before, typed) {
  final digits = typed.text.replaceAll(RegExp(r'\D'), '');
  final kept = digits.length > 6 ? digits.substring(0, 6) : digits;
  if (!_canBecomeDate(kept)) return before;
  final text = [
    for (var start = 0; start < kept.length; start += 2)
      kept.substring(start, start + 2 > kept.length ? kept.length : start + 2),
  ].join('.');
  return TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );
});

/// Whether the first digits of a birth date, as they are typed, can still
/// end in a day of the calendar: a month 01–12, a day 01 up to the month's
/// last (29 February only in a leap year).
bool _canBecomeDate(String digits) {
  if (digits.length > 2 && digits[2].compareTo('1') > 0) return false;
  if (digits.length > 3) {
    final month = int.parse(digits.substring(2, 4));
    if (month < 1 || month > 12) return false;
  }
  if (digits.length > 4 && digits[4].compareTo('3') > 0) return false;
  if (digits.length == 6) return birthDateOfText(digits) != null;
  return true;
}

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
