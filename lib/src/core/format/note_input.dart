/// What a member types into the tasting note's form, read the way the form
/// keeps it: a day as 2020.01.05 and a price in whole won.
library;

import '../contract/api.g.dart';

/// [input] as a day, 2020.01.05, or null when it is not one.
///
/// Its digits are read: eight as YYYYMMDD and six as YYMMDD in this
/// century (200115 is 2020.01.15). A form with separators (2020.1.5,
/// 2020-01-05, 2020/1/5) is read by its parts. Anything else, a day that is
/// not on the calendar, and a day after [today] are not days.
String? normalizeDay(String input, {DateTime? today}) {
  final text = input.trim();
  if (text.isEmpty || RegExp(r'[^0-9.\-/\s]').hasMatch(text)) return null;
  final parts = text
      .split(RegExp(r'[.\-/\s]+'))
      .where((part) => part.isNotEmpty)
      .toList();
  final int year;
  final int month;
  final int day;
  if (parts.length == 3) {
    if (parts[0].length != 4 && parts[0].length != 2) return null;
    if (parts[1].length > 2 || parts[2].length > 2) return null;
    final y = int.parse(parts[0]);
    year = parts[0].length == 2 ? 2000 + y : y;
    month = int.parse(parts[1]);
    day = int.parse(parts[2]);
  } else if (parts.length == 1) {
    final digits = parts.single;
    if (digits.length == 8) {
      year = int.parse(digits.substring(0, 4));
      month = int.parse(digits.substring(4, 6));
      day = int.parse(digits.substring(6, 8));
    } else if (digits.length == 6) {
      year = 2000 + int.parse(digits.substring(0, 2));
      month = int.parse(digits.substring(2, 4));
      day = int.parse(digits.substring(4, 6));
    } else {
      return null;
    }
  } else {
    return null;
  }
  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) {
    return null;
  }
  final now = today ?? DateTime.now();
  if (date.isAfter(DateTime(now.year, now.month, now.day))) return null;
  return dotDay(date);
}

/// Whether [digits], the first digits of a day as they are typed, can still
/// end in a day of the calendar, read either way [normalizeDay] reads
/// digits: YYMMDD of this century, or YYYYMMDD of a year from 1900. A
/// digit that leaves neither is not let in (13 as the month, 32 as the day).
bool canBecomeDay(String digits) {
  if (digits.isEmpty) return true;
  if (!RegExp(r'^\d+$').hasMatch(digits) || digits.length > 8) return false;
  bool fits(String yearDigits, String rest, int Function(String) yearOf) {
    if (rest.isNotEmpty && rest[0].compareTo('1') > 0) return false;
    if (rest.length >= 2) {
      final month = int.parse(rest.substring(0, 2));
      if (month < 1 || month > 12) return false;
    }
    if (rest.length >= 3 && rest[2].compareTo('3') > 0) return false;
    if (rest.length == 4) {
      final year = yearOf(yearDigits);
      final month = int.parse(rest.substring(0, 2));
      final day = int.parse(rest.substring(2, 4));
      final date = DateTime(year, month, day);
      return day > 0 && date.month == month && date.day == day;
    }
    return true;
  }

  final short =
      digits.length <= 6 &&
      (digits.length <= 2 ||
          fits(
            digits.substring(0, 2),
            digits.substring(2),
            (y) => 2000 + int.parse(y),
          ));
  final long =
      (digits[0] == '1' || digits[0] == '2') &&
      (digits.length < 2 ||
          digits.substring(0, 2) == '19' ||
          digits.substring(0, 2) == '20') &&
      (digits.length <= 4 ||
          fits(digits.substring(0, 4), digits.substring(4), int.parse));
  return short || long;
}

/// A day as the form shows it: 2020.01.05.
String dotDay(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year.toString().padLeft(4, '0')}.'
      '${two(date.month)}.${two(date.day)}';
}

/// The day of 2020.01.05, as [normalizeDay] writes it.
DateTime? dayOfDot(String dotted) {
  final parts = dotted.split('.');
  if (parts.length != 3) return null;
  final values = parts.map(int.tryParse).toList();
  if (values.contains(null)) return null;
  return DateTime(values[0]!, values[1]!, values[2]!);
}

/// The whole won typed into [input], its digits only; null with none or
/// outside the bounds the contract keeps a price within.
int? parseWon(String input) {
  final digits = input.replaceAll(RegExp('[^0-9]'), '');
  if (digits.isEmpty || digits.length > 8) return null;
  final won = int.parse(digits);
  return won < TastingNote.priceWonMin || won > TastingNote.priceWonMax
      ? null
      : won;
}

/// 80000 as 80,000.
String groupWon(int won) {
  final digits = won.toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

/// [input] as stars, 0.5 to 5 in halves: a number between halves is
/// rounded to the nearest half (3.2 is 3.0, 3.3 is 3.5). Null when it is
/// not a number, or rounds to less than 0.5 or more than 5.
double? parseRating(String input) {
  final text = input.trim();
  if (!RegExp(r'^(\d+(\.\d*)?|\.\d+)$').hasMatch(text)) return null;
  final value = (double.parse(text) * 2).round() / 2;
  if (value < .5 || value > 5) return null;
  return value;
}
