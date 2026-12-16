import 'dart:typed_data';

import '../../../core/contract/api.g.dart'
    show
        Friend,
        FriendFeed,
        FriendInvitation,
        FriendInvite,
        FriendNoteCurious,
        NoteSharing;
import '../../../core/errors/connection_failure.dart';

export '../../../core/contract/api.g.dart'
    show
        Friend,
        FriendFeed,
        FriendInvitation,
        FriendInvite,
        FriendNote,
        FriendNoteCurious,
        NoteSharing,
        TasteFitBadge;

/// How taking a friend invitation ended.
enum FriendAcceptStatus {
  /// The two are friends now.
  friends,
  already,

  /// The member's own invitation.
  self,

  /// None that lasts.
  notFound,
}

typedef FriendAccept = ({FriendAcceptStatus status, Friend? friend});

/// 친구 as the app asks the server for it.
abstract interface class FriendsGateway {
  /// The member's friends, the newest first.
  Future<List<Friend>> friends();

  /// The member's own invitation: a link's token.
  Future<FriendInvite> myInvite();

  /// Whose invitation a link's [token] is.
  Future<FriendInvitation> invitation(String token);

  /// Takes an invitation by a link's [token].
  Future<FriendAccept> accept(String token);

  /// The member's own profile photo url; null without one.
  Future<String?> myPhoto();

  /// Uploads [bytes] (JPG, PNG or WebP) as the profile photo and returns its url.
  Future<String?> setPhoto(Uint8List bytes);

  Future<void> removePhoto();

  Future<void> remove(String userId);

  /// The friends' shown notes, the newest first; [before] is the last one
  /// of the page already read.
  Future<FriendFeed> feed({DateTime? before});

  /// Says 나도 궁금해요 to a note, or takes it back.
  Future<FriendNoteCurious> toggleCurious(String recordId);

  /// Whether new records are shown to friends and, with [recordId],
  /// whether that record is.
  Future<NoteSharing> sharing({String? recordId});

  Future<NoteSharing> setSharing({
    bool? shareNew,
    String? recordId,
    bool? public,
  });
}

class FriendsGatewayException implements Exception, RewordedFailure {
  const FriendsGatewayException({this.code, this.cause});

  /// The function's `error_code` when it answered with one.
  final String? code;

  /// What the call failed with, when it was not a refusal with a [code].
  @override
  final Object? cause;
}
