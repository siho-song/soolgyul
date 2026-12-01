/// `2026.06.18`: the date as the app writes it, without an intl dependency.
String formatDotDate(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year}.${two(date.month)}.${two(date.day)}';
}

/// `내일 오후 3시 20분`: when [moment] comes, in Korean time (UTC+9), said
/// from [now]: 오늘, 내일, or the month and day. A moment between minutes
/// is said at the next minute, so that nothing is said too early.
String formatKoreanMoment(DateTime moment, DateTime now) {
  DateTime korean(DateTime value) =>
      value.toUtc().add(const Duration(hours: 9));
  var at = korean(moment);
  final whole = DateTime.utc(at.year, at.month, at.day, at.hour, at.minute);
  at = whole == at ? whole : whole.add(const Duration(minutes: 1));
  final today = korean(now);
  final day = DateTime.utc(at.year, at.month, at.day);
  final daysAhead = day
      .difference(DateTime.utc(today.year, today.month, today.day))
      .inDays;
  final date = switch (daysAhead) {
    0 => '오늘',
    1 => '내일',
    _ => '${at.month}월 ${at.day}일',
  };
  final half = at.hour < 12 ? '오전' : '오후';
  final hour = at.hour % 12 == 0 ? 12 : at.hour % 12;
  final minute = at.minute == 0 ? '' : ' ${at.minute}분';
  return '$date $half $hour시$minute';
}
