import 'dart:typed_data';

import '../../../core/contract/api.g.dart'
    show
        BottleShare,
        BottleShareLink,
        Friend,
        FriendFeed,
        FriendNoticeList,
        FriendRequest,
        FriendSearchPerson,
        NoteReaction,
        NoteReactionKind;
import '../../../core/errors/connection_failure.dart';

export '../../../core/contract/api.g.dart'
    show
        BottleShare,
        BottleShareLink,
        Friend,
        FriendFeed,
        FriendNote,
        FriendNotice,
        FriendNoticeList,
        FriendRequest,
        FriendSearchPerson,
        NoteReaction,
        NoteReactionKind,
        TasteFitBadge;

/// How taking a bottle share link or accepting a request ended.
enum FriendAcceptStatus {
  /// The two are friends now.
  friends,
  already,

  /// The member's own link.
  self,

  /// No such link or request.
  notFound,
}

/// How a link or a request was taken; [share] is the bottle of a bottle
/// share link.
typedef FriendAccept = ({
  FriendAcceptStatus status,
  Friend? friend,
  BottleShare? share,
});

/// 친구 as the app asks the server for it.
/// A friends source that remembers what the 피드 tab and 마이페이지 last read,
/// so they draw at once instead of after asking again.
abstract interface class RemembersFriends {
  /// The friends and every friend's first notes the last reads answered in
  /// this run; `null` before any.
  List<Friend>? get rememberedFriends;
  FriendFeed? get rememberedFeed;

  /// The member's own photo as the phone kept it from the last read;
  /// `null` when there is none.
  Future<String?> keptMyPhoto();

  /// Forgets what the signed-out account read.
  void forget();
}

abstract interface class FriendsGateway {
  /// The member's friends, the newest first.
  Future<List<Friend>> friends();

  /// A link to one bottle: the bottle itself or the member's own record of
  /// it, and a short [message] (60 characters at most). The token never ends.
  Future<BottleShareLink> createShare({
    String? drinkId,
    String? recordId,
    String? message,
  });

  /// What a bottle share link shows the signed-in member, with whether the
  /// two are friends; nobody is befriended by reading it.
  Future<BottleShare> share(String token);

  /// Takes a bottle share link by its [token]: the two are friends at once.
  Future<FriendAccept> acceptShare(String token);

  /// The member whose nickname is exactly [nickname] (case and outer spaces
  /// ignored), with how they stand to the member; null when nobody has it.
  Future<FriendSearchPerson?> search(String nickname);

  /// Asks [userId] to be friends. The status says how it ended: `requested`,
  /// `friends` (they had asked first), `already`, `self` or `not_found`.
  Future<String> request(String userId);

  /// The requests others made to the member, the newest first.
  Future<List<FriendRequest>> requests();

  /// Accepts the request [userId] made.
  Future<FriendAccept> acceptRequest(String userId);

  /// Declines the request [userId] made.
  Future<void> declineRequest(String userId);

  /// Takes back the request the member made to [userId].
  Future<void> cancelRequest(String userId);

  /// The member's own profile photo url; null without one.
  Future<String?> myPhoto();

  /// Uploads [bytes] (JPG, PNG or WebP) as the profile photo and returns its url.
  Future<String?> setPhoto(Uint8List bytes);

  Future<void> removePhoto();

  Future<void> remove(String userId);

  /// The friends' shown notes, the newest first; [before] is the last one
  /// of the page already read, [friendId] limits them to one friend's. With
  /// [mine] the notes are the member's own that friends can see (내 피드).
  Future<FriendFeed> feed({
    DateTime? before,
    String? friendId,
    bool mine = false,
  });

  /// Sets or clears [kind] on a note, and gives the note's reactions as they
  /// are now.
  Future<List<NoteReaction>> react(String recordId, NoteReactionKind kind);

  /// The member's notices, the newest first, 30 a page; [before] is the
  /// time of the last one of the page already read. Reading marks nothing.
  Future<FriendNoticeList> notices({DateTime? before});

  /// How many notices are unread, for the bell.
  Future<int> unreadNotices();

  /// Marks every notice read, or only the one [id].
  Future<void> readNotices({String? id});

  /// Deletes the notice [id] from the inbox.
  Future<void> deleteNotice(String id);

  /// Whether friends see the member's record [recordId].
  Future<bool> recordPublic(String recordId);

  Future<void> setRecordPublic(String recordId, {required bool public});
}

class FriendsGatewayException implements Exception, RewordedFailure {
  const FriendsGatewayException({this.code, this.cause});

  /// The function's `error_code` when it answered with one.
  final String? code;

  /// What the call failed with, when it was not a refusal with a [code].
  @override
  final Object? cause;
}
