import 'friends_gateway.dart';

/// Every sentence of 친구 in the app.
abstract final class FriendsWords {
  static const ok = '확인';
  static const more = '더 보기';
  static const noName = '이름 없음';
  static const actionFailed = '처리하지 못했어요. 잠시 후 다시 시도해 주세요.';

  // The feed's 친구 part.
  static const feedFailed = '친구들의 기록을 불러오지 못했어요';
  static const noteMenu = '더 보기';
  static String? revisit(String? answer) => switch (answer) {
    'want_again' => '또 마시고 싶대요',
    'would_accept_again' => '무난했대요',
    'do_not_want_again' => '다시는 안 마신대요',
    _ => null,
  };

  /// How the bottle fits the member, in a word; none for a bottle that was
  /// not judged.
  static String? badge(TasteFitBadge badge) => switch (badge) {
    TasteFitBadge.star => '딱 맞음',
    TasteFitBadge.neutral => '무난',
    TasteFitBadge.unfamiliar => '낯선',
    TasteFitBadge.caution => '아쉬움',
    TasteFitBadge.noInfo || TasteFitBadge.unknown => null,
  };
  static String curious(int count) => count > 0 ? '나도 궁금해요 $count' : '나도 궁금해요';
  static const noteFitLead = '내 입맛엔';
  static String noteDay(DateTime day) => '${day.month}.${day.day}';

  // Nothing to read yet, and no friend at all.
  static const emptyTitle = '친구가 기록을 보여 주면 여기에 떠요';
  static const emptyBody = '친구의 기록에 나도 궁금해요를 눌러 보세요.';
  static const onboardTitle = '친구가 생기면\n술 고르기가 더 쉬워져요';
  static const onboardFitTitle = '친구 기록과 내 입맛 판정';
  static const onboardFitBody = '친구가 마신 술이 내 입맛에 맞는지 바로 확인해요.';
  static const emptyInvite = '친구 초대하기';

  // The member's own invitation, sent as a link.
  static const addTitle = '친구 추가';
  static const inviteLasts = '초대는 만든 지 24시간 동안 쓸 수 있어요.';
  static const inviteFailed = '초대를 만들지 못했어요. 잠시 후 다시 시도해 주세요.';
  static const shareLink = '링크 보내기';
  static const copyLink = '초대 링크 복사';
  static const copied = '복사했어요';
  static String shareText(String? name) =>
      '${name == null ? '' : '$name님이 '}술결 친구 초대를 보냈어요. 서로 마신 술을 구경해 봐요.';
  static const takeAction = '친구 맺기';

  // Taking an invitation a link carries.
  static String linkTitle(String? name) =>
      name == null ? '친구 초대가 왔어요' : '$name님이 친구 초대를 보냈어요';
  static const linkBody = '친구가 되면 서로 마신 술을 구경할 수 있어요.';
  static const linkGoneTitle = '지난 초대예요';
  static const linkGone = '초대를 찾지 못했어요. 친구에게 링크를 다시 받아 주세요.';
  static String made(String? name) =>
      name == null ? '친구가 됐어요.' : '$name님과 친구가 됐어요.';
  static String? refusal(FriendAcceptStatus status) => switch (status) {
    FriendAcceptStatus.friends || FriendAcceptStatus.already => null,
    FriendAcceptStatus.self => '내 초대예요. 친구에게 보내 주세요.',
    FriendAcceptStatus.notFound => '초대를 찾지 못했어요. 링크를 다시 확인해 주세요.',
  };
  static const acceptFailed = '친구를 맺지 못했어요. 잠시 후 다시 시도해 주세요.';

  // 내 친구 관리.
  static const manageTitle = '내 친구 관리';
  static const manageAction = '친구 관리';
  static const shareNew = '새 기록을 친구에게 보여 주기';
  static const shareNewHint = '끄면 앞으로 남기는 기록은 나만 봐요.';
  static String listTitle(int count) => '내 친구 $count';
  static const together = '초대로 친구가 됐어요';
  static const listFailed = '친구를 불러오지 못했어요';
  static const manageEmpty = '아직 친구가 없어요';
  static const manageInvite = '친구 초대하기';

  // A friend's menu.
  static const remove = '친구 끊기';
  static String removeAsk(String name) => '$name님과 친구를 끊을까요?';
  static const removeBody = '다시 초대를 주고받으면 또 친구가 돼요.';

  // Showing a record to friends.
  static const sharingTitle = '친구에게 보여 줄까요?';
  static const sharingBody =
      '병 사진, 한 줄 평, 다시 마실 마음만 보여요. 누구와·어디서·가격·산 곳은 안 보여요.';
  static const sharingYes = '보여 줄게요';
  static const sharingNo = '나만 볼게요';
  static const sharingRow = '친구에게 보이기';
  static const sharingSheetTitle = '이 기록 친구 공개';
}
