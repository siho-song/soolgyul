import 'package:flutter/material.dart';

import '../../../../widgets/app_colour_icon.dart';
import '../../../../widgets/app_snack_bar.dart';
import '../../data/friends_gateway.dart';
import '../../data/friends_words.dart';
import 'visibility_sheet.dart';

/// 공개 범위 of one record: 내 친구 or 나만 보기. Opens with the record's
/// present choice (나만 보기 for a record never shown), keeps the choice on
/// 확인, and leaves the record as it was when dismissed. Gives the new choice
/// (true: 내 친구) once it is saved, null when nothing changed.
Future<bool?> showRecordVisibility(
  BuildContext context,
  FriendsGateway gateway, {
  required String recordId,
}) async {
  var before = false;
  try {
    before = await gateway.recordPublic(recordId);
  } on FriendsGatewayException {
    // Unread, it opens as private: the safe side.
  }
  if (!context.mounted) return null;
  final show = await showVisibilitySheet<bool>(
    context,
    title: FriendsWords.visibilityTitle,
    selected: before,
    options: const <VisibilityOption<bool>>[
      VisibilityOption<bool>(
        id: 'friends',
        value: true,
        title: FriendsWords.visibilityFriends,
        icon: AppColourIconAsset.friends,
      ),
      VisibilityOption<bool>(
        id: 'private',
        value: false,
        title: FriendsWords.visibilityPrivate,
        icon: AppColourIconAsset.private,
      ),
    ],
  );
  if (show == null || show == before) return null;
  try {
    await gateway.setRecordPublic(recordId, public: show);
    return show;
  } on FriendsGatewayException catch (error) {
    if (context.mounted) {
      showAppSnackBar(context, failureLine(error, FriendsWords.actionFailed));
    }
    return null;
  }
}
