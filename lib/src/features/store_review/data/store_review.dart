import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Bottle fits a member looks at before the store's review sheet is asked
/// for: the first ones are too early to judge the app by.
const storeReviewFitsBefore = 3;

/// The wait from the first fit looked at, for the same reason.
const storeReviewFirstWait = Duration(days: 2);

/// The shortest wait between two asks.
const storeReviewGap = Duration(days: 120);

/// What this phone remembers of the fits looked at and the last ask.
class StoreReviewRecord {
  const StoreReviewRecord({
    this.fitsSeen = 0,
    this.firstFitSeen,
    this.lastAsked,
  });

  final int fitsSeen;
  final DateTime? firstFitSeen;
  final DateTime? lastAsked;
}

/// Whether the store's review sheet may be asked for now.
bool mayAskForStoreReview({
  required StoreReviewRecord record,
  required DateTime now,
}) {
  if (record.fitsSeen < storeReviewFitsBefore) return false;
  final first = record.firstFitSeen;
  if (first == null || now.difference(first) < storeReviewFirstWait) {
    return false;
  }
  final last = record.lastAsked;
  return last == null || now.difference(last) >= storeReviewGap;
}

/// The phone's own review sheet of the App Store or Google Play, and what
/// this phone remembers of asking for it.
abstract interface class StoreReview {
  /// Counts a fit just looked at, and returns the record with it counted.
  Future<StoreReviewRecord> countFit(DateTime at);

  /// Asks the phone for the review sheet. The phone decides whether it
  /// shows (both stores limit how often); false when it cannot show one.
  Future<bool> request();

  Future<void> rememberAsked(DateTime at);
}

class DeviceStoreReview implements StoreReview {
  const DeviceStoreReview();

  static const _fitsKey = 'store-review.fits';
  static const _firstKey = 'store-review.first-fit';
  static const _lastKey = 'store-review.last-asked';

  @override
  Future<StoreReviewRecord> countFit(DateTime at) async {
    final preferences = await SharedPreferences.getInstance();
    final fits = (preferences.getInt(_fitsKey) ?? 0) + 1;
    await preferences.setInt(_fitsKey, fits);
    var first = preferences.getInt(_firstKey);
    if (first == null) {
      first = at.millisecondsSinceEpoch;
      await preferences.setInt(_firstKey, first);
    }
    final last = preferences.getInt(_lastKey);
    return StoreReviewRecord(
      fitsSeen: fits,
      firstFitSeen: DateTime.fromMillisecondsSinceEpoch(first),
      lastAsked: last == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(last),
    );
  }

  @override
  Future<bool> request() async {
    final review = InAppReview.instance;
    if (!await review.isAvailable()) return false;
    await review.requestReview();
    return true;
  }

  @override
  Future<void> rememberAsked(DateTime at) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setInt(_lastKey, at.millisecondsSinceEpoch);
  }
}
