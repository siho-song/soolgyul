import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/design/app_tokens.dart';
import 'package:soolgyul/src/widgets/app_icon.dart';
import 'package:soolgyul/src/widgets/app_icon_button.dart';
import 'package:soolgyul/src/widgets/app_surface.dart';
import 'package:soolgyul/src/features/records/data/record_price.dart';
import 'package:soolgyul/src/features/preferences/data/preference_history_content.dart';
import 'package:soolgyul/src/features/preferences/data/preference_history_providers.dart';
import 'package:soolgyul/src/features/preferences/presentation/history/preference_history_screen.dart';
import '../support/app_test_harness.dart';
import '../support/provider_harness.dart';

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

HistoryRecord _record(
  String id,
  DateTime at, {
  String title = '샤토 테스트',
  String? category = 'wine',
  String label = '와인',
  String? note,
  RecordPrice? price,
  String? companionPlace,
  String? pairing,
  double? rating,
}) => HistoryRecord(
  resultId: id,
  title: title,
  categoryKey: category,
  categoryLabel: label,
  recordedAt: at,
  note: note,
  price: price,
  companionPlace: companionPlace,
  pairing: pairing,
  rating: rating,
);

class _History implements PreferenceHistoryGateway {
  _History(this.records, {this.fail = false, this.latest});
  final List<HistoryRecord> records;
  bool fail;

  /// What the newest-record lookup answers; `null` keeps the tab on today.
  DateTime? latest;
  final months = <DateTime>[];

  @override
  Future<DateTime?> latestRecordedAt() async => latest;

  @override
  Future<List<HistoryRecord>> loadAll() => throw UnimplementedError();

  @override
  Future<List<HistoryRecord>> loadMonth(DateTime month) async {
    months.add(month);
    if (fail) throw StateError('offline');
    return [
      for (final record in records)
        if (record.recordedAt.year == month.year &&
            record.recordedAt.month == month.month)
          record,
    ];
  }
}

void main() {
  testWidgets('the tab opens on the month of the newest record', (
    tester,
  ) async {
    final history = _History([
      _record('r-june', DateTime(2026, 6, 3, 20), title: '라 크라사드'),
    ], latest: DateTime(2026, 6, 3, 20));
    await pumpTestScreen(
      tester,
      withProviders(
        history: history,
        child: PreferenceHistoryScreen(
          onOpenCard: (_) {},
          today: DateTime(2026, 11, 8, 9),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2026년 6월'), findsOneWidget);
    expect(find.text('6월의 기록'), findsOneWidget);
    expect(find.text('라 크라사드'), findsOneWidget);
    expect(history.months, [DateTime(2026, 6)]);
  });

  group('calendar cells', () {
    test('mark each recorded day with its kinds and pad whole weeks', () {
      final days = historyMonthDays(DateTime(2026, 6), [
        _record('a', DateTime(2026, 6, 3, 20)),
        _record(
          'b',
          DateTime(2026, 6, 3, 22),
          category: 'whisky',
          label: '위스키',
        ),
        _record('c', DateTime(2026, 7, 1)),
      ]);
      // June 2026 starts on a Monday: one leading Sunday, five weeks.
      expect(days, hasLength(35));
      expect(days.first.text, '31');
      expect(days.first.muted, isTrue);
      final third = days[3];
      expect(third.text, '3');
      expect(third.rings, [AppDataColors.wine, AppDataColors.whisky]);
      expect(days.where((day) => day.rings.isNotEmpty), hasLength(1));
    });

    test('meta reads kind, date and 12-hour time', () {
      expect(
        _record('a', DateTime(2026, 6, 18, 20, 5)).meta,
        '와인 · 2026.06.18 8:05 PM',
      );
      expect(
        _record('a', DateTime(2026, 6, 18, 0, 30)).meta,
        '와인 · 2026.06.18 12:30 AM',
      );
    });
  });

  testWidgets(
    'lists the month, a tapped day narrows it, a second tap widens it',
    (tester) async {
      final opened = <String>[];
      final history = _History([
        _record('r-june', DateTime(2026, 6, 18, 20), note: '부드러웠어요'),
        _record('r-june-b', DateTime(2026, 6, 18, 22), title: '샤토 둘째'),
        _record(
          'r-june-2',
          DateTime(2026, 6, 20, 21),
          title: '라프로익 10',
          category: 'whisky',
          label: '위스키',
        ),
        _record('r-july', DateTime(2026, 7, 2, 19), title: '닷사이 45'),
      ], latest: DateTime(2026, 6, 20, 21));
      await pumpTestScreen(
        tester,
        withProviders(
          history: history,
          child: PreferenceHistoryScreen(
            onOpenCard: opened.add,
            today: DateTime(2026, 8, 18, 9),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final selected = find.byKey(
        const ValueKey<String>('history-selected-day'),
      );
      expect(find.text('2026년 6월'), findsOneWidget);
      expect(find.text('6월의 기록'), findsOneWidget);
      expect(find.text('총 3개'), findsOneWidget);
      expect(selected, findsNothing);
      // The list is the last thing in the tab: no summary box under it.
      expect(find.textContaining('한눈에 보기'), findsNothing);
      // The calendar and the records lie on the page with no box, a line
      // between them, and the records end the content.
      final content = find.byKey(const ValueKey<String>('history-content'));
      final list = find.byKey(const ValueKey<String>('history-list-6월'));
      expect(
        find.descendant(of: content, matching: find.byType(AppSurface)),
        findsNothing,
      );
      expect(
        find.descendant(of: content, matching: find.byType(AppSectionRule)),
        findsOneWidget,
      );
      expect(tester.getBottomLeft(content).dy, tester.getBottomLeft(list).dy);
      expect(tester.getTopLeft(list).dx, tester.getTopLeft(content).dx);

      await _tapVisible(
        tester,
        find.byKey(const ValueKey<String>('history-record-r-june')),
      );
      expect(opened, ['r-june']);

      final day20 = find.byKey(const ValueKey<String>('history-day-20'));
      await _tapVisible(tester, day20);
      expect(find.text('6월 20일의 기록'), findsOneWidget);
      expect(find.text('총 1개'), findsOneWidget);
      expect(find.text('라프로익 10'), findsOneWidget);
      expect(selected, findsOneWidget);

      final day5 = find.byKey(const ValueKey<String>('history-day-5'));
      await _tapVisible(tester, day5);
      expect(find.text('6월 5일에는 남긴 기록이 없어요.'), findsOneWidget);

      await _tapVisible(tester, day5);
      expect(find.text('6월의 기록'), findsOneWidget);
      expect(find.text('총 3개'), findsOneWidget);
      expect(selected, findsNothing);

      // Another month opens on the whole month.
      await _tapVisible(tester, day20);
      await _tapVisible(tester, find.byTooltip('다음 달 보기'));
      expect(find.text('2026년 7월'), findsOneWidget);
      expect(find.text('7월의 기록'), findsOneWidget);
      expect(find.text('닷사이 45'), findsOneWidget);

      await _tapVisible(tester, find.byTooltip('다음 달 보기'));
      expect(find.text('8월에는 남긴 기록이 없어요.'), findsOneWidget);
      expect(history.months, [
        DateTime(2026, 6),
        DateTime(2026, 7),
        DateTime(2026, 8),
      ]);

      // This month is the last one.
      final next = find.ancestor(
        of: find.byTooltip('다음 달 보기'),
        matching: find.byType(AppIconButton),
      );
      expect(tester.widget<AppIconButton>(next).onPressed, isNull);
    },
  );

  testWidgets('the month arrows are small circles that take a tap in a 44 '
      'box, level with the month between them', (tester) async {
    await pumpTestScreen(
      tester,
      withProviders(
        history: _History(const []),
        child: PreferenceHistoryScreen(
          onOpenCard: (_) {},
          today: DateTime(2026, 8, 18, 9),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final previous = find.ancestor(
      of: find.byTooltip('이전 달 보기'),
      matching: find.byType(AppIconButton),
    );
    final next = find.ancestor(
      of: find.byTooltip('다음 달 보기'),
      matching: find.byType(AppIconButton),
    );
    expect(tester.getSize(previous), const Size.square(32));
    expect(tester.getSize(next), const Size.square(32));
    final month = find.text('2026년 8월');
    expect(tester.getCenter(previous).dy, tester.getCenter(month).dy);
    // The 44 boxes around the circles stand at the page's two edges.
    final content = tester.getRect(
      find.byKey(const ValueKey<String>('history-content')),
    );
    const slop = (AppSizes.minimumTapTarget - 32) / 2;
    expect(tester.getRect(previous).left - content.left, slop);
    expect(content.right - tester.getRect(next).right, slop);

    // The far corner of the 44 box around the 32 circle.
    await tester.tapAt(tester.getRect(previous).topLeft - const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('2026년 7월'), findsOneWidget);
  });

  testWidgets('기록 검색 is a chip at the right end of the title\'s line; '
      'without a search to open there is none', (tester) async {
    var opened = 0;
    Future<void> pump({required bool search, Size? viewport}) => pumpTestScreen(
      tester,
      withProviders(
        history: _History(const []),
        child: PreferenceHistoryScreen(
          onOpenCard: (_) {},
          onOpenSearch: search ? () => opened++ : null,
          today: DateTime(2026, 8, 18, 9),
        ),
      ),
      viewport: viewport ?? defaultAppTestViewport,
    );
    final chip = find.byKey(const ValueKey<String>('history-search-chip'));
    final title = find.text('기록');
    final card = find.byKey(const ValueKey<String>('history-content'));

    await pump(search: false);
    await tester.pumpAndSettle();
    expect(chip, findsNothing);
    final titleAlone = tester.getRect(title);
    final cardAlone = tester.getRect(card);

    await pump(search: true);
    await tester.pumpAndSettle();
    // The chip moves neither the title nor the calendar under it.
    expect(tester.getRect(title), titleAlone);
    expect(tester.getRect(card), cardAlone);
    expect(
      find.descendant(of: chip, matching: find.text('기록 검색')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: chip, matching: find.byType(AppIcon)),
      findsOneWidget,
    );
    expect(tester.getCenter(chip).dy, tester.getCenter(title).dy);
    expect(tester.getRect(chip).right, cardAlone.right);
    expect(tester.getSize(chip).height, AppSizes.minimumTapTarget);
    expect(tester.getRect(chip).top, greaterThanOrEqualTo(0));
    expect(tester.getRect(chip).bottom, lessThanOrEqualTo(cardAlone.top));

    await tester.tap(chip);
    expect(opened, 1);

    // A narrow phone with large text keeps both on the line.
    await pump(search: true, viewport: const Size(360, 780));
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(title).right, lessThan(tester.getRect(chip).left));
  });

  testWidgets('a picked day is let go when the month shown changes under it', (
    tester,
  ) async {
    final history = _History([
      _record('r-june', DateTime(2026, 6, 20, 21), title: '라프로익 10'),
      _record('r-july', DateTime(2026, 7, 2, 19), title: '닷사이 45'),
    ], latest: DateTime(2026, 6, 20, 21));
    await pumpTestScreen(
      tester,
      withProviders(
        history: history,
        child: PreferenceHistoryScreen(
          onOpenCard: (_) {},
          today: DateTime(2026, 7, 2, 21),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('history-day-20')),
    );
    expect(find.text('6월 20일의 기록'), findsOneWidget);

    // A record saved now makes this month the newest record's.
    history.latest = DateTime(2026, 7, 2, 19);
    ProviderScope.containerOf(
      tester.element(find.byType(PreferenceHistoryScreen)),
    ).invalidate(historyLatestProvider);
    await tester.pumpAndSettle();

    expect(find.text('2026년 7월'), findsOneWidget);
    expect(find.text('7월의 기록'), findsOneWidget);
    expect(find.text('닷사이 45'), findsOneWidget);
  });

  testWidgets('on Android the month control opens the Material date picker', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      withProviders(
        history: _History([
          _record('r', DateTime(2026, 6, 20, 21), title: '라프로익 10'),
        ]),
        child: PreferenceHistoryScreen(
          onOpenCard: (_) {},
          today: DateTime(2026, 6, 18),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tapVisible(
      tester,
      find.byKey(const ValueKey<String>('history-month-selector')),
    );
    expect(find.byType(DatePickerDialog), findsOneWidget);
    // The picker cannot go past today.
    final dialog = find.byType(DatePickerDialog);
    await tester.tap(find.descendant(of: dialog, matching: find.text('17')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: dialog, matching: find.byType(TextButton)).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('6월 17일에는 남긴 기록이 없어요.'), findsOneWidget);
  });

  testWidgets('a failed month offers a retry', (tester) async {
    final history = _History([
      _record('r', DateTime(2026, 6, 18, 20)),
    ], fail: true);
    await pumpTestScreen(
      tester,
      withProviders(
        history: history,
        child: PreferenceHistoryScreen(
          onOpenCard: (_) {},
          today: DateTime(2026, 6, 18),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('기록을 불러오지 못했어요'), findsOneWidget);

    history.fail = false;
    await _tapVisible(tester, find.text('다시 시도'));
    expect(find.text('6월의 기록'), findsOneWidget);
  });

  testWidgets('a picked day goes back to the whole month by a second tap', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      withProviders(
        history: _History([
          _record('a', DateTime(2026, 6, 3, 20)),
          _record('b', DateTime(2026, 6, 20, 20)),
        ]),
        child: PreferenceHistoryScreen(
          onOpenCard: (_) {},
          today: DateTime(2026, 6, 25),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final selected = find.byKey(const ValueKey<String>('history-selected-day'));
    final day20 = find.byKey(const ValueKey<String>('history-day-20'));
    expect(find.text('6월의 기록'), findsOneWidget);

    // No words lead back to the month: the picked day itself does.
    await _tapVisible(tester, day20);
    expect(find.text('6월 20일의 기록'), findsOneWidget);
    expect(find.text('총 1개'), findsOneWidget);
    expect(find.textContaining('전체 보기'), findsNothing);
    await _tapVisible(tester, day20);
    expect(find.text('6월의 기록'), findsOneWidget);
    expect(find.text('총 2개'), findsOneWidget);
    expect(selected, findsNothing);

    // A day without a record: the line alone, the day still picked.
    final day5 = find.byKey(const ValueKey<String>('history-day-5'));
    await _tapVisible(tester, day5);
    expect(find.text('6월 5일에는 남긴 기록이 없어요.'), findsOneWidget);
    expect(find.textContaining('전체 보기'), findsNothing);
    expect(selected, findsOneWidget);
    await _tapVisible(tester, day5);
    expect(find.text('6월의 기록'), findsOneWidget);
    expect(selected, findsNothing);
  });

  testWidgets('the memo mark on a record takes a tap a little outside it', (
    tester,
  ) async {
    final opened = <String>[];
    await pumpTestScreen(
      tester,
      withProviders(
        history: _History([
          _record('a', DateTime(2026, 6, 1, 20), note: '다음에 또.'),
        ]),
        child: PreferenceHistoryScreen(
          onOpenCard: opened.add,
          today: DateTime(2026, 6, 18),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final mark = find.byKey(const ValueKey<String>('history-record-note-a'));
    await tester.ensureVisible(mark);
    await tester.pumpAndSettle();
    // The box's own size: the rect on screen is off by a rounding where
    // the page stopped scrolling.
    expect(tester.getSize(mark), const Size.square(32));
    final rect = tester.getRect(mark);

    // The far corner of a 44pt target around the 32pt mark.
    await tester.tapAt(rect.topLeft - const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('다음에 또.'), findsOneWidget);
    expect(opened, isEmpty, reason: 'the card under the mark is not opened');
  });

  testWidgets('a record shows only its facts; its note opens from a mark', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      withProviders(
        history: _History([
          _record(
            'a',
            DateTime(2026, 6, 1, 20, 10),
            note: '다음에 또.',
            price: const RecordPrice(amount: 52000, place: '와인샵'),
            companionPlace: '친구와 집에서',
            pairing: '스테이크',
            rating: 4.5,
          ),
          _record('b', DateTime(2026, 6, 2, 20)),
        ]),
        child: PreferenceHistoryScreen(
          onOpenCard: (_) {},
          today: DateTime(2026, 6, 18),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('와인 · 2026.06.01 8:10 PM'), findsOneWidget);
    for (final (name, written) in const <(String, String)>[
      ('구매 정보', '52,000원 · 와인샵'),
      ('누구와 어디서', '친구와 집에서'),
      ('페어링', '스테이크'),
    ]) {
      final label = find.text(name);
      expect(label, findsOneWidget, reason: name);
      // The value stands beside its grey name, on the same line.
      expect(
        tester.getCenter(find.text(written)).dy,
        moreOrLessEquals(tester.getCenter(label).dy, epsilon: 1),
      );
    }
    expect(
      find.byKey(const ValueKey<String>('history-record-rating-a')),
      findsOneWidget,
    );
    // Four and a half of five, as the 테이스팅 노트 draws them.
    Finder stars(AppIconAsset icon) => find.descendant(
      of: find.byKey(const ValueKey<String>('history-record-rating-a')),
      matching: find.byWidgetPredicate((w) => w is AppIcon && w.icon == icon),
    );
    expect(stars(AppIconAsset.starFill), findsNWidgets(4));
    expect(stars(AppIconAsset.starHalf), findsOneWidget);
    expect(stars(AppIconAsset.star), findsNothing);
    // A record with nothing written shows the kind and time alone.
    expect(find.text('와인 · 2026.06.02 8:00 PM'), findsOneWidget);
    for (final key in <String>[
      'history-record-rating-b',
      'history-record-facts-b',
    ]) {
      expect(find.byKey(ValueKey<String>(key)), findsNothing);
    }
    // Neither tags nor the card's line nor a way to unfold one.
    expect(find.textContaining('더 보기', findRichText: true), findsNothing);

    // The note is off the card; only the record that has one gets the mark.
    expect(find.text('다음에 또.'), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('history-record-note-b')),
      findsNothing,
    );
    // The first record's mark is in view; scrolling the carousel to it
    // with ensureVisible would push it past the left edge.
    await tester.tap(
      find.byKey(const ValueKey<String>('history-record-note-a')),
    );
    await tester.pumpAndSettle();
    expect(find.text('총평'), findsOneWidget);
    expect(find.text('다음에 또.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('term-tooltip-close')));
    await tester.pumpAndSettle();
    expect(find.text('다음에 또.'), findsNothing);
  });

  testWidgets(
    'every record is as tall as the day\'s fullest and ends inside it',
    (tester) async {
      await pumpTestScreen(
        tester,
        withProviders(
          history: _History([
            _record('a', DateTime(2026, 6, 1, 20)),
            _record(
              'b',
              DateTime(2026, 6, 1, 21),
              price: const RecordPrice(place: '편의점'),
              companionPlace: '혼자 집에서, 비 오는 날 창가에 앉아 오래 천천히 마셨어요',
              pairing: '치즈',
              rating: 3,
            ),
          ]),
          child: PreferenceHistoryScreen(
            onOpenCard: (_) {},
            today: DateTime(2026, 6, 18),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final carousel = find.byKey(
        const ValueKey<String>('history-day-carousel'),
      );
      final facts = find.byKey(
        const ValueKey<String>('history-record-facts-b'),
      );
      await tester.drag(carousel, const Offset(-300, 0));
      await tester.pumpAndSettle();
      final clip = tester.getRect(
        find
            .descendant(
              of: find.byKey(const ValueKey<String>('history-record-b')),
              matching: find.byType(ClipRect),
            )
            .first,
      );
      // The slide clips its content to the card; the last fact ends inside.
      expect(tester.getRect(facts).bottom, lessThanOrEqualTo(clip.bottom));
      // A long line stays on one line, cut short.
      expect(
        tester.getSize(find.textContaining('혼자 집에서')).height,
        lessThan(2 * 13 * 1.5),
      );
    },
  );

  testWidgets('without a gateway every month is empty', (tester) async {
    await pumpTestScreen(
      tester,
      withProviders(
        history: null,
        child: PreferenceHistoryScreen(
          onOpenCard: (_) {},
          today: DateTime(2026, 6, 18),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('6월에는 남긴 기록이 없어요.'), findsOneWidget);
  });

  test(
    'a day cell tells a screen reader whether it has records and their kinds',
    () {
      final days = historyMonthDays(DateTime(2026, 6), [
        _record('a', DateTime(2026, 6, 3, 20)),
        _record('b', DateTime(2026, 6, 3, 21)),
        _record(
          'c',
          DateTime(2026, 6, 3, 22),
          category: 'whisky',
          label: '위스키',
        ),
      ]);
      expect(days[3].spokenLabel, '6월 3일, 기록 3개(와인, 위스키)');
      expect(days[4].spokenLabel, '6월 4일, 기록 없음');
      expect(days.first.spokenLabel, isNull);
    },
  );

  testWidgets('a failed pull keeps the month and says it could not read it', (
    tester,
  ) async {
    final history = _History([_record('r', DateTime(2026, 6, 18, 20))]);
    late ProviderContainer container;
    await pumpTestScreen(
      tester,
      withProviders(
        history: history,
        child: PreferenceHistoryScreen(
          onOpenCard: (_) {},
          today: DateTime(2026, 6, 18),
          onRefresh: () async => container.invalidate(historyMonthProvider),
        ),
      ),
    );
    await tester.pumpAndSettle();
    container = ProviderScope.containerOf(
      tester.element(find.byType(PreferenceHistoryScreen)),
    );
    expect(find.text('6월의 기록'), findsOneWidget);
    expect(find.bySemanticsLabel('6월 18일, 기록 1개(와인)'), findsOneWidget);

    history.fail = true;
    await tester.fling(find.text('6월의 기록'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.text('6월의 기록'), findsOneWidget);
    expect(find.text('기록을 새로 불러오지 못했어요. 잠시 후 다시 시도해 주세요.'), findsOneWidget);
  });
}
