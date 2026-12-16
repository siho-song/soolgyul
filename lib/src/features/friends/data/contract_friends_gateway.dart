import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../../core/contract/api.g.dart';
import 'friends_gateway.dart';

/// 친구 through the contract.
class ContractFriendsGateway implements FriendsGateway {
  const ContractFriendsGateway(this._api, this._upload);

  final SoolgyulApi _api;
  final ApiUpload _upload;

  @override
  Future<List<Friend>> friends() =>
      _asked(() async => (await _api.getMyFriends()).friends);

  @override
  Future<FriendInvite> myInvite() => _asked(_api.getMyFriendInvite);

  @override
  Future<FriendInvitation> invitation(String token) =>
      _asked(() => _api.getFriendInvitation(token: token));

  @override
  Future<FriendAccept> accept(String token) => _asked(() async {
    final answer = await _api.acceptFriendInvite(token: token);
    return (
      status: switch (answer.status) {
        'friends' => FriendAcceptStatus.friends,
        'already' => FriendAcceptStatus.already,
        'self' => FriendAcceptStatus.self,
        _ => FriendAcceptStatus.notFound,
      },
      friend: answer.friend,
    );
  });

  @override
  Future<String?> myPhoto() =>
      _asked(() async => (await _api.getMyProfilePhoto()).photoUrl);

  @override
  Future<String?> setPhoto(Uint8List bytes) => _asked(() async {
    final format = _photoFormat(bytes);
    final target = await _api.getProfilePhotoUpload(
      sha256: sha256.convert(bytes).toString(),
      format: format.wire,
    );
    await _upload(target.uploadUrl, bytes, contentType: format.mime);
    return (await _api.setMyProfilePhoto(photo: target.photo)).photoUrl;
  });

  @override
  Future<void> removePhoto() =>
      _asked(() => _api.setMyProfilePhoto(photo: null));

  @override
  Future<void> remove(String userId) =>
      _asked(() => _api.removeFriend(userId: userId));

  @override
  Future<FriendFeed> feed({DateTime? before}) =>
      _asked(() => _api.getFriendFeed(before: before));

  @override
  Future<FriendNoteCurious> toggleCurious(String recordId) =>
      _asked(() => _api.toggleFriendNoteCurious(recordId: recordId));

  @override
  Future<NoteSharing> sharing({String? recordId}) =>
      _asked(() => _api.getNoteSharing(recordId: recordId));

  @override
  Future<NoteSharing> setSharing({
    bool? shareNew,
    String? recordId,
    bool? public,
  }) => _asked(
    () => _api.setNoteSharing(
      shareNew: shareNew,
      recordId: recordId,
      public: public,
    ),
  );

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

({SupportPhotoFormat wire, String mime}) _photoFormat(Uint8List bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff) {
    return (wire: SupportPhotoFormat.jpg, mime: 'image/jpeg');
  }
  const png = [137, 80, 78, 71, 13, 10, 26, 10];
  if (bytes.length >= 8 &&
      List.generate(8, (i) => bytes[i] == png[i]).every((v) => v)) {
    return (wire: SupportPhotoFormat.png, mime: 'image/png');
  }
  if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.take(4)) == 'RIFF' &&
      String.fromCharCodes(bytes.skip(8).take(4)) == 'WEBP') {
    return (wire: SupportPhotoFormat.webp, mime: 'image/webp');
  }
  throw const FormatException('JPG, PNG, WebP only');
}
