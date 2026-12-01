/// What a record's drink cost and where it was bought, as the member wrote
/// them on the 테이스팅 노트. Either may be missing.
class RecordPrice {
  const RecordPrice({this.amount, this.place})
    : assert(amount != null || place != null);

  /// Whole won; null when only the place is written.
  final int? amount;

  /// Where it was bought, in the member's words; null when not written.
  final String? place;

  /// '38,000원 · 와인샵': the price and, when written, where.
  String get infoLine => <String>[
    if (amount case final won?) '${formatWon(won)}원',
    ?place,
  ].join(' · ');

  /// '구매 정보 : 38,000원 · 와인샵'
  String get line => '구매 정보 : $infoLine';

  @override
  bool operator ==(Object other) =>
      other is RecordPrice && other.amount == amount && other.place == place;

  @override
  int get hashCode => Object.hash(amount, place);
}

/// 38000 as '38,000'.
String formatWon(int value) {
  final digits = value.toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}
