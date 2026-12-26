import '../../../core/catalog/drink_type.dart';

/// What 내 술 취향 (the page behind home's 어느새 파악당한 내 술 취향) says around
/// the server's words.
abstract final class MyTasteWords {
  static const pageTitle = '결이의 관찰 일지';

  /// 술결러님의 위스키 취향은, over the nickname; the first record's is a
  /// first impression.
  static String eyebrow(String nickname, DrinkType kind, {required bool one}) {
    final whose = nickname.isEmpty ? '나의' : '$nickname님의';
    return '$whose ${kind.label} ${one ? '첫인상' : '취향'}은';
  }

  static const lookalike = '나랑 닮은 술';
  static const before = '전에는 ';
  static const beforeEnd = '였어요';
  static const more = '더보기';

  static const oneRecordHint = '지금은 점 하나지만, 기록이 모이면 좋아하시는 범위가 보여요.';
  static const liked = '좋아하신 자리';
  static const minded = '아쉬워하신 자리';
  static const aromas = '자주 끌리신 향';
  static const aromasOfOne = '느끼신 향';

  static const moments = '취향이 바뀐 순간';
  static const now = '지금';

  static String unknownTitle(DrinkType kind) => '${kind.label} 취향은 아직 모르겠어요';
  static String unknownBody(DrinkType kind) =>
      '기록이 하나만 있어도\n${_like(kind)} 닮으셨는지 알려 드려요.';

  /// There are records of the 주종, but none of a bottle taken well.
  static String notYetTitle(DrinkType kind) => '${kind.label} 취향은 조금 더 지켜볼게요';
  static String notYetBody(DrinkType kind) =>
      '마음에 드신 기록이 생기면\n${_like(kind)} 닮으셨는지 알려 드려요.';

  static String _like(DrinkType kind) =>
      '어떤 ${kind.label}${kind == DrinkType.wine ? '과' : '와'}';

  static const record = '기록하기';
  static const loadFailed = '취향을 불러오지 못했어요.';
}
