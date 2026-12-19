import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../../core/contract/api.g.dart';
import 'friends_gateway.dart';
import 'profile_photo_bytes.dart';

/// 친구 through the contract.
class ContractFriendsGateway implements FriendsGateway {
  const ContractFriendsGateway(this._api, this._upload);

  final SoolgyulApi _api;
  final ApiUpload _upload;

  @override
  Future<List<Friend>> friends() =>
      _asked(() async => (await _api.getMyFriends()).friends);

  @override
  Future<FriendSearchPerson?> search(String nickname) =>
      _asked(() async => (await _api.searchFriend(nickname: nickname)).person);

  @override
  Future<String> request(String userId) =>
      _asked(() async => (await _api.requestFriend(userId: userId)).status);

  @override
  Future<List<FriendRequest>> requests() =>
      _asked(() async => (await _api.getFriendRequests()).incoming);

  @override
  Future<FriendAccept> acceptRequest(String userId) => _asked(() async {
    final answer = await _api.acceptFriendRequest(userId: userId);
    return (
      status: _statusOf(answer.status),
      friend: answer.friend,
      share: null,
    );
  });

  @override
  Future<void> declineRequest(String userId) =>
      _asked(() => _api.declineFriendRequest(userId: userId));

  @override
  Future<void> cancelRequest(String userId) =>
      _asked(() => _api.cancelFriendRequest(userId: userId));

  @override
  Future<BottleShareLink> createShare({
    String? drinkId,
    String? recordId,
    String? message,
  }) => _asked(
    () => _api.createBottleShare(
      drinkId: drinkId,
      recordId: recordId,
      message: message,
    ),
  );

  @override
  Future<BottleShare> share(String token) =>
      _asked(() => _api.getBottleShare(token: token));

  @override
  Future<FriendAccept> acceptShare(String token) => _asked(() async {
    final answer = await _api.acceptBottleShare(token: token);
    return (
      status: _statusOf(answer.status),
      friend: answer.friend,
      share: answer.share,
    );
  });

  static FriendAcceptStatus _statusOf(String status) => switch (status) {
    'friends' => FriendAcceptStatus.friends,
    'already' => FriendAcceptStatus.already,
    'self' => FriendAcceptStatus.self,
    _ => FriendAcceptStatus.notFound,
  };

  @override
  Future<String?> myPhoto() =>
      _asked(() async => (await _api.getMyProfilePhoto()).photoUrl);

  /// Uploads the picture alone ([pictureOnly]), never the camera's notes beside it.
  @override
  Future<String?> setPhoto(Uint8List bytes) => _asked(() async {
    final png = await pictureOnly(bytes);
    final target = await _api.getProfilePhotoUpload(
      sha256: sha256.convert(png).toString(),
      format: SupportPhotoFormat.png,
    );
    await _upload(target.uploadUrl, png, contentType: 'image/png');
    return (await _api.setMyProfilePhoto(photo: target.photo)).photoUrl;
  });

  @override
  Future<void> removePhoto() =>
      _asked(() => _api.setMyProfilePhoto(photo: null));

  @override
  Future<void> remove(String userId) =>
      _asked(() => _api.removeFriend(userId: userId));

  @override
  Future<FriendFeed> feed({
    DateTime? before,
    String? friendId,
    bool mine = false,
  }) => _asked(
    () => _api.getFriendFeed(
      before: before,
      friendId: friendId,
      mine: mine ? true : null,
    ),
  );

  @override
  Future<List<NoteReaction>> react(String recordId, NoteReactionKind kind) =>
      _asked(
        () async => (await _api.reactToFriendNote(
          recordId: recordId,
          kind: kind,
        )).reactions,
      );

  @override
  Future<FriendNoticeList> notices({DateTime? before}) => _asked(
    () => _api.getFriendNotices(before: before?.toUtc().toIso8601String()),
  );

  @override
  Future<int> unreadNotices() =>
      _asked(() async => (await _api.getFriendNoticesUnread()).unread);

  @override
  Future<void> readNotices({String? id}) =>
      _asked(() => _api.readFriendNotices(id: id));

  @override
  Future<void> deleteNotice(String id) =>
      _asked(() => _api.deleteFriendNotice(id: id));

  @override
  Future<bool> recordPublic(String recordId) => _asked(
    () async => (await _api.getNoteSharing(recordId: recordId)).recordPublic,
  );

  @override
  Future<void> setRecordPublic(String recordId, {required bool public}) =>
      _asked(() => _api.setNoteSharing(recordId: recordId, public: public));

  static Future<T> _asked<T>(Future<T> Function() ask) async {
    try {
      return await ask();
    } on ApiFailure catch (failure) {
      throw FriendsGatewayException(code: failure.code);
    } catch (error) {
      throw FriendsGatewayException(cause: error);
    }
  }
}
