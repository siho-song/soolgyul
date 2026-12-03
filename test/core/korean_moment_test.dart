import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/format/dates.dart';

void main() {
  // 2026-12-02 10:00 in Korea.
  final now = DateTime.utc(2026, 12, 2, 1);

  test('a moment is said in Korean time from today: 오늘, 내일 or the day', () {
    // 2026-12-02 15:20 in Korea.
    expect(
      formatKoreanMoment(DateTime.utc(2026, 12, 2, 6, 20), now),
      '오늘 오후 3시 20분',
    );
    // 2026-12-03 09:00 in Korea, though still the 2nd in UTC.
    expect(formatKoreanMoment(DateTime.utc(2026, 12, 3), now), '내일 오전 9시');
    expect(
      formatKoreanMoment(DateTime.utc(2026, 12, 4, 3, 5), now),
      '12월 4일 오후 12시 5분',
    );
  });

  test('midnight and noon read as 12시, and a moment between minutes '
      'is said at the next one', () {
    expect(formatKoreanMoment(DateTime.utc(2026, 12, 2, 15), now), '내일 오전 12시');
    expect(
      formatKoreanMoment(DateTime.utc(2026, 12, 2, 3, 19, 30), now),
      '오늘 오후 12시 20분',
    );
    expect(
      formatKoreanMoment(DateTime.utc(2026, 12, 2, 5, 59, 1), now),
      '오늘 오후 3시',
    );
  });
}
