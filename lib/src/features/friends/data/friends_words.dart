import 'friends_gateway.dart';

/// Every sentence of 친구 in the app.
abstract final class FriendsWords {
  static const ok = '확인';
  static const cancel = '취소';
  static const more = '더 보기';
  static const moreFailed = '더 불러오지 못했어요.';
  static const noName = '이름 없음';
  static const actionFailed = '처리하지 못했어요. 잠시 후 다시 시도해 주세요.';

  // The feed's 친구 part.
  static const feedFailed = '친구들의 기록을 불러오지 못했어요';

  // 내 피드: the member's own notes as friends see them.
  static const myFeedRow = '내 피드';
  static const myFeedTitle = '내 피드';
  static const myFeedEmpty = '친구에게 보이는 기록이 아직 없어요.';
  static const myFeedMadePrivate = '나만 보기로 바꿨어요';
  static const myFeedFailed = '내 피드를 불러오지 못했어요';
  static const noteMenu = '더 보기';

  /// How the bottle fits the member, in a word; none for a bottle that was
  /// not judged.
  static String? badge(TasteFitBadge badge) => switch (badge) {
    TasteFitBadge.star => '딱 맞음',
    TasteFitBadge.neutral => '무난',
    TasteFitBadge.unfamiliar => '낯선',
    TasteFitBadge.caution => '아쉬움',
    TasteFitBadge.noInfo || TasteFitBadge.unknown => null,
  };
  // 찜: saying it also puts the drink among 내 술 저장고. No number is shown.

  // The light reactions under a note.
  static String reactionLabel(NoteReactionKind kind) => switch (kind) {
    NoteReactionKind.cheers => '건배',
    NoteReactionKind.yummy => '맛있겠다',
    NoteReactionKind.tried => '나도 마셔봤어',
    NoteReactionKind.drinkTogether => '같이 마시자',
    NoteReactionKind.unknown => '',
  };

  static const reactionAdd = '반응 남기기';

  /// The picture of a reaction, in the app's own assets.
  static String? reactionPicture(NoteReactionKind kind) => switch (kind) {
    NoteReactionKind.cheers => 'assets/icons/reactions/cheers.png',
    NoteReactionKind.yummy => 'assets/icons/reactions/yummy.png',
    NoteReactionKind.tried => 'assets/icons/reactions/tried.png',
    NoteReactionKind.drinkTogether =>
      'assets/icons/reactions/drink_together.png',
    NoteReactionKind.unknown => null,
  };

  // The day a note was recorded, under its reactions: today, "N days ago"
  // within the week, then the day, with the year when it is not this year's.
  static const recordedToday = '오늘';
  static const recordedDaysAgo = '{N}일 전';
  static const recordedMonthDay = '{M}월 {D}일';
  static const recordedYearMonthDay = '{Y}년 {M}월 {D}일';

  /// The recorded day [at] as read on [now], both by the device's own days.
  static String recordedDay(DateTime at, DateTime now) {
    final day = at.toLocal();
    final today = now.toLocal();
    final passed = DateTime.utc(
      today.year,
      today.month,
      today.day,
    ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
    if (passed <= 0) return recordedToday;
    if (passed < 7) return recordedDaysAgo.replaceAll('{N}', '$passed');
    final template = day.year == today.year
        ? recordedMonthDay
        : recordedYearMonthDay;
    return template
        .replaceAll('{Y}', '${day.year}')
        .replaceAll('{M}', '${day.month}')
        .replaceAll('{D}', '${day.day}');
  }

  // One friend's page with nothing to read yet.
  static const emptyTitle = '친구가 기록을 보여 주면 여기에 떠요';

  /// The slides of the 친구 part before any friend: [title, body] each.
  static const onboardSlides = <(String, String)>[
    ('어젯밤 내 친구는 뭐 마셨을까?', '친구와 기록을 공유하고 취향을 넓혀보세요'),
    ('혼자 알기 아까운 술이라면', '짧은 한마디 얹어 친구에게 보내요'),
  ];

  // Adding a friend: find by nickname, ask, and the other accepts.
  static const searchTitle = '친구 추가';
  static const searchHint = '친구의 닉네임을 입력해 주세요';
  static const searchNone = '이 닉네임을 쓰는 친구가 없어요';
  static const addFriend = '친구 추가';
  static const requestSent = '친구 요청을 보냈어요';
  static const accept = '수락';
  static const decline = '거절';
  static const alreadyFriends = '친구';
  static const itsMe = '나';
  static String requestsTitle(int count) => '받은 친구 요청 $count';
  static const requestGone = '요청을 찾지 못했어요';
  static const deleteNotice = '삭제';
  static String made(String? name) =>
      name == null ? '친구가 됐어요.' : '$name님과 친구가 됐어요.';

  // 알림.
  static const noticesTitle = '알림';
  static const noticesAction = '알림';
  static const noticesEmpty = '아직 알림이 없어요';
  static const noticesFailed = '알림을 불러오지 못했어요';
  static String noticeLine(FriendNotice notice) {
    final name = notice.actor.name ?? noName;
    return switch (notice.kind) {
      'friend_request' => '$name님이 친구 요청을 보냈어요',
      'friend_made' => '$name님과 친구가 되었어요',
      _ => name,
    };
  }

  /// How long ago, in the words a notice wears.
  static String ago(DateTime at, DateTime now) {
    final passed = now.difference(at);
    if (passed.inMinutes < 1) return '방금';
    if (passed.inHours < 1) return '${passed.inMinutes}분 전';
    if (passed.inDays < 1) return '${passed.inHours}시간 전';
    final (day, today) = (at.toLocal(), now.toLocal());
    if (passed.inDays == 1 &&
        DateTime(today.year, today.month, today.day - 1).day == day.day) {
      return '어제';
    }
    if (passed.inDays < 7) return '${passed.inDays}일 전';
    return '${day.month}.${day.day}';
  }

  // Opening a link a friend sent: a bottle share makes the two friends at
  // once.
  static const linkGone = '링크를 찾지 못했어요. 보낸 분께 링크를 다시 받아 주세요.';
  static const acceptFailed = '링크를 열지 못했어요. 잠시 후 다시 시도해 주세요.';

  // A bottle a friend sent: it opens on the drink's own page, and once that
  // is closed, home offers to befriend the sender.
  static String befriendTitle(String name) => '$name님을 친구로 추가할까요?';
  static const befriendBody = '피드에서 서로 마신 술과 기록을 함께 나눌 수 있어요.';
  static const befriend = '친구 맺기';
  static String befriended(String name) => '$name님과 친구가 됐어요';
  static const befriendClose = '닫기';
  static const noSender = '보낸 분';

  // A note's rows on the feed card.
  static const sectionPairing = '페어링';
  static const sectionServing = '음용 방식';

  // One friend's notes.
  static String friendNotesTitle(String name) => '$name님의 기록';

  // 내 친구 관리.
  static const manageTitle = '내 친구 관리';
  static String listTitle(int count) => '내 친구 $count';
  static const listFailed = '친구를 불러오지 못했어요';
  static const manageEmpty = '아직 친구가 없어요';

  // A friend's menu.
  static const remove = '친구 끊기';
  static String removeAsk(String name) => '$name님과 친구를 끊을까요?';

  // Who sees a record (공개 범위).
  static const visibilityTitle = '공개 범위';
  static const visibilityFriends = '내 친구';
  static const visibilityPrivate = '나만 보기';
}

/// The share card and 내 노트함. Placeholders the product edits.
abstract final class ShareWords {
  // The page the composer is.
  static const cancel = '취소';
  static const composerTitle = '지인에게 추천하기';
  static const kakao = '카카오톡으로 공유';
  static const share = '공유';
  static const shareTooltip = '공유';
  static const messageHint = '이거 한번 마셔 봐, 네 취향일 거야';
  static const messageMax = 300;

  /// Said when a message is typed or pasted past [messageMax].
  static const tooLong = '300자까지 쓸 수 있어요';

  static const sendFailed = '공유하지 못했어요. 잠시 후 다시 시도해 주세요.';

  /// The words on the button of the message KakaoTalk sends.
  static const messageButton = '술결에서 보기';

  // 내 노트함.
  static const favoritesRow = '내 노트함';
  static const favoritesTitle = '내 노트함';
  static const favoritesLoadFailed = '내 노트함을 불러오지 못했어요';
  static const favoritesEmpty = '아직 노트함에 저장한 노트가 없어요';
  static const favoritesToRecords = '내 기록 보러가기';
  static const taken = '내 노트함에서 뺐어요.';
  static const makeFavorite = '내 노트함에 저장';
  static const unmakeFavorite = '내 노트함에서 빼기';
  static const favoriteMade = '내 노트함에 저장했어요';
  static const shareCard = '카드 공유';
  static const favoriteFailed = '처리하지 못했어요. 잠시 후 다시 시도해 주세요.';
  static const notDrunk = '마셔 본 술만 내 노트함에 저장할 수 있어요.';
}
