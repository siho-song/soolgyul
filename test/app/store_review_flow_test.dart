import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/app/app.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/store_review/data/store_review.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import 'package:soolgyul/src/navigation/app_route.dart';

import '../support/app_test_harness.dart';
import '../support/fake_search.dart';

const _balvenie = CatalogDrink(
  id: 'balvenie-12',
  displayName: '발베니 12년 더블우드',
  category: DrinkCategory.whisky,
  styleLabel: '싱글 몰트 위스키',
  abvPercent: 40,
);

/// A phone whose first fit was looked at [daysAgo] days ago and that can
/// show the review sheet.
class _Review implements StoreReview {
  _Review({int daysAgo = 3})
    : record = StoreReviewRecord(
        firstFitSeen: DateTime.now().subtract(Duration(days: daysAgo)),
      );

  StoreReviewRecord record;
  int requests = 0;

  @override
  Future<StoreReviewRecord> countFit(DateTime at) async =>
      record = StoreReviewRecord(
        fitsSeen: record.fitsSeen + 1,
        firstFitSeen: record.firstFitSeen ?? at,
        lastAsked: record.lastAsked,
      );

  @override
  Future<bool> request() async {
    requests++;
    return true;
  }

  @override
  Future<void> rememberAsked(DateTime at) async => record = StoreReviewRecord(
    fitsSeen: record.fitsSeen,
    firstFitSeen: record.firstFitSeen,
    lastAsked: at,
  );
}

Future<void> _pumpApp(
  WidgetTester tester,
  _Review review, {
  bool hasCards = true,
}) async {
  useTestViewport(tester);
  openAppAtDebugRoute(AppRoute.tasteFitSearch);
  final catalog = FakeCatalog(const <CatalogDrink>[_balvenie]);
  await tester.pumpWidget(
    App(
      catalogSearchGateway: catalog,
      tasteFitGateway: FakeTasteFit(
        catalog: catalog,
        fitAnswer(<TasteFitVerdict>[
          fitVerdict(_balvenie.id, TasteFitBadge.star, headline: 'headline'),
        ], hasCards: hasCards),
      ),
      sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
      storeReview: review,
    ),
  );
  await tester.pumpAndSettle();
  // The search starts on 와인; the bottle is a whisky.
  await tester.tap(find.text('위스키'));
  await tester.pumpAndSettle();
}

/// Picks the bottle from the search, then goes back from its fit.
Future<void> _lookAtFit(WidgetTester tester) async {
  await typeSearch(tester, '발베니');
  await tester.tap(find.text('발베니 12년 더블우드'));
  await tester.pumpAndSettle();
  await tester.binding.handlePopRoute();
  for (var i = 0; i < 3; i++) {
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('the third fit looked at asks for a review, the fourth not', (
    tester,
  ) async {
    final review = _Review();
    await _pumpApp(tester, review);

    await _lookAtFit(tester);
    await _lookAtFit(tester);
    expect(review.record.fitsSeen, 2);
    expect(review.requests, 0);

    await _lookAtFit(tester);
    expect(review.requests, 1);
    expect(review.record.lastAsked, isNotNull);

    await _lookAtFit(tester);
    expect(review.record.fitsSeen, 4);
    expect(review.requests, 1);
  });

  testWidgets('a fit shown to a member without cards is not counted', (
    tester,
  ) async {
    final review = _Review();
    await _pumpApp(tester, review, hasCards: false);

    for (var i = 0; i < 3; i++) {
      await _lookAtFit(tester);
    }
    expect(review.record.fitsSeen, 0);
    expect(review.requests, 0);
  });

  group('mayAskForStoreReview', () {
    final now = DateTime(2026, 12, 9);

    test('waits for three fits and two days from the first', () {
      expect(
        mayAskForStoreReview(
          record: StoreReviewRecord(
            fitsSeen: 2,
            firstFitSeen: now.subtract(const Duration(days: 5)),
          ),
          now: now,
        ),
        isFalse,
      );
      expect(
        mayAskForStoreReview(
          record: StoreReviewRecord(
            fitsSeen: 3,
            firstFitSeen: now.subtract(const Duration(days: 1)),
          ),
          now: now,
        ),
        isFalse,
      );
      expect(
        mayAskForStoreReview(
          record: StoreReviewRecord(
            fitsSeen: 3,
            firstFitSeen: now.subtract(const Duration(days: 2)),
          ),
          now: now,
        ),
        isTrue,
      );
    });

    test('asks again only after 120 days', () {
      StoreReviewRecord askedDaysAgo(int days) => StoreReviewRecord(
        fitsSeen: 10,
        firstFitSeen: now.subtract(const Duration(days: 300)),
        lastAsked: now.subtract(Duration(days: days)),
      );
      expect(
        mayAskForStoreReview(record: askedDaysAgo(119), now: now),
        isFalse,
      );
      expect(mayAskForStoreReview(record: askedDaysAgo(120), now: now), isTrue);
    });
  });
}
