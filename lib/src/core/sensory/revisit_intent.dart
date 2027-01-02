/// The revisit answer after choosing a drink, including legacy skips.
enum RevisitIntent { wantAgain, wouldAcceptAgain, doNotWantAgain, unsure }

/// What the revisit question asks and the answers it offers, as every place
/// that asks it writes them: the questionnaire, and the 테이스팅 노트 where
/// it is answered again.
class RevisitQuestion {
  static const title = '이 술, 다음에 또 마시고 싶나요?';
  static const options = <(RevisitIntent, String)>[
    (RevisitIntent.wantAgain, '꼭 다시 마시고 싶어요'),
    (RevisitIntent.wouldAcceptAgain, '무난하게 괜찮았어요'),
    (RevisitIntent.doNotWantAgain, '아니요, 다른 술을 마셔볼래요'),
  ];

  /// The record's first page asks it short, the answers on one line, with
  /// the drink's look asked under it.
  static const recordTitle = '재음용 의사';
  static const recordOptions = <(RevisitIntent, String)>[
    (RevisitIntent.wantAgain, '있음'),
    (RevisitIntent.wouldAcceptAgain, '애매함'),
    (RevisitIntent.doNotWantAgain, '없음'),
  ];

  static RevisitIntent? fromStoredName(String value) => value == 'unknown'
      ? RevisitIntent.unsure
      : RevisitIntent.values.asNameMap()[value];

  /// A skip is not one of the three answers offered on the record.
  static String recordLabel(RevisitIntent? intent) {
    if (intent == null || intent == RevisitIntent.unsure) return '건너뜀';
    return recordOptions.firstWhere((option) => option.$1 == intent).$2;
  }
}
