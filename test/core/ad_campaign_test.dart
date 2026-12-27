import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/ad_campaign.dart';

import '../support/memory_browser_keep.dart';

void main() {
  final now = DateTime.utc(2026, 12, 27);
  const tagged =
      '?utm_source=Meta&utm_medium=PAID&utm_campaign=winter&utm_content=소주_1&fbclid=secret';
  final keep = MemoryBrowserKeep();
  AdVisit? read(String query, [int days = 0]) => AdVisit.read(
    Uri.parse('https://app.test/$query'),
    keep,
    now: now.add(Duration(days: days)),
  );
  setUp(keep.values.clear);
  test('only named tags are kept, a direct visit never extends the week', () {
    expect(read(''), isNull);
    final visit = read(tagged)!;
    expect(visit.source, 'meta');
    expect(visit.medium, 'paid');
    expect(visit.campaign, 'winter');
    expect(visit.content, '소주_1');
    expect(keep.values.toString(), isNot(contains('secret')));
    expect(read('', 6)?.at, now);
    expect(read('', 7), isNull);
    expect(keep.values, isEmpty);
  });
  test('a partial or invalid visit replaces all old fields', () {
    read(tagged);
    final visit = read('?utm_campaign=spring&utm_content=bad%40address')!;
    expect(visit.campaign, 'spring');
    expect(visit.content, isNull);
    expect(read('')!.source, isNull);
    expect(read('')!.medium, isNull);
    expect(read('?utm_campaign=bad%2Fpath'), isNull);
    expect(read(''), isNull);
  });
  test('undated and future visits do not count', () {
    keep.write('ad_campaign', 'winter');
    expect(read(''), isNull);
    read(tagged);
    expect(read('', -1), isNull);
  });
}
