import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/features/friends/presentation/widgets/social_ui.dart';
import 'package:soolgyul/src/core/contract/api.g.dart' show ApiFailure;
import 'package:soolgyul/src/features/profile/data/profile_preferences_gateway.dart';
import 'package:soolgyul/src/features/profile/presentation/profile_screens.dart';

import '../support/fake_social.dart';

// The profile page: a photo picked is uploaded through the gateway, and the
// sheet takes it down; the nickname row opens the nickname popup.

void main() {
  final bytes = Uint8List.fromList(<int>[0xff, 0xd8, 0xff, 1, 2, 3]);

  Future<(FakeFriends, List<String?>)> pump(
    WidgetTester tester, {
    String? photoUrl,
    Future<Uint8List?> Function(ImageSource source)? pick,
    DateTime? changeableAt,
    NicknameSaver? onSave,
  }) async {
    final gateway = FakeFriends()..photo = photoUrl;
    final changed = <String?>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ProfileEditScreen(
            gateway: gateway,
            nickname: '민지',
            photoUrl: photoUrl,
            onSaveNickname: onSave ?? (_) async => true,
            nicknameChangeableAt: changeableAt,
            now: () => DateTime(2026, 12, 17),
            onPhotoChanged: changed.add,
            pick: pick ?? (_) async => bytes,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (gateway, changed);
  }

  Finder key(String name) => find.byKey(ValueKey<String>(name));

  testWidgets('a photo picked from the album is uploaded and shown', (
    tester,
  ) async {
    ImageSource? asked;
    final (gateway, changed) = await pump(
      tester,
      pick: (source) async {
        asked = source;
        return bytes;
      },
    );
    expect(tester.getSize(find.byType(SocialAvatar)), const Size(112, 112));
    await tester.tap(key('profile-photo'));
    await tester.pumpAndSettle();
    expect(find.text('프로필 사진 설정'), findsOneWidget);
    expect(find.text('앨범에서 선택'), findsOneWidget);
    expect(find.text('기본 이미지 적용'), findsOneWidget);
    expect(find.text('취소'), findsOneWidget);
    expect(find.text('사진 찍기'), findsNothing);
    await tester.tap(find.text('앨범에서 선택'));
    await tester.pumpAndSettle();
    expect(asked, ImageSource.gallery);
    expect(gateway.uploaded, [bytes]);
    expect(changed, ['https://photos.test/me.jpg']);
    expect(
      tester.widget<SocialAvatar>(find.byType(SocialAvatar)).photoUrl,
      'https://photos.test/me.jpg',
    );
  });

  testWidgets('the default image choice takes the photo down', (tester) async {
    final (gateway, changed) = await pump(
      tester,
      photoUrl: 'https://photos.test/me.jpg',
    );
    await tester.tap(key('profile-photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('기본 이미지 적용'));
    await tester.pumpAndSettle();
    expect(gateway.done, contains('removePhoto'));
    expect(changed, [null]);
    expect(
      tester.widget<SocialAvatar>(find.byType(SocialAvatar)).photoUrl,
      null,
    );
  });

  testWidgets('a photo that could not be uploaded says so and keeps the '
      'face', (tester) async {
    final (gateway, changed) = await pump(
      tester,
      pick: (_) async => throw StateError('no camera'),
    );
    await tester.tap(key('profile-photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('앨범에서 선택'));
    await tester.pumpAndSettle();
    expect(gateway.uploaded, isEmpty);
    expect(changed, isEmpty);
    expect(find.textContaining('사진을 올리지 못했어요'), findsOneWidget);
  });

  testWidgets('the nickname row shows the nickname and opens its popup', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('닉네임'), findsOneWidget);
    expect(find.text('민지'), findsOneWidget);
    expect(find.text('사진은 친구에게만 보여요.'), findsOneWidget);
    await tester.tap(key('profile-nickname-edit'));
    await tester.pumpAndSettle();
    expect(find.byType(NicknameEditPopup), findsOneWidget);
  });

  testWidgets('the 변경 chip opens the nickname popup, and the nickname and '
      'both chips share one centre line', (tester) async {
    await pump(tester);
    final line = tester.getCenter(find.text('민지')).dy;
    expect(tester.getCenter(key('profile-nickname-copy')).dy, closeTo(line, 1));
    expect(
      tester.getCenter(key('profile-nickname-change')).dy,
      closeTo(line, 1),
    );
    expect(find.text('변경'), findsOneWidget);
    await tester.tap(key('profile-nickname-change'));
    await tester.pumpAndSettle();
    expect(find.byType(NicknameEditPopup), findsOneWidget);
  });

  testWidgets('the nickname row copies the nickname and a toast says so, '
      'without opening the popup', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pump(tester);
    expect(key('profile-nickname-copy'), findsOneWidget);
    await tester.tap(key('profile-nickname-copy'));
    await tester.pumpAndSettle();
    expect(copied, <String>['민지']);
    expect(find.text('닉네임을 복사했어요'), findsOneWidget);
    expect(find.byType(NicknameEditPopup), findsNothing);
  });

  testWidgets('SocialAvatar shows a photo when given one, the initial '
      'otherwise', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: <Widget>[
            SocialAvatar('민지', photoUrl: 'https://photos.test/me.jpg'),
            SocialAvatar('하린'),
          ],
        ),
      ),
    );
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('하린'.substring(0, 1)), findsOneWidget);
  });

  testWidgets('the copy and change chips do not touch', (tester) async {
    await pump(tester);
    expect(key('profile-nickname-chip-gap'), findsOneWidget);
    expect(
      tester.getTopLeft(key('profile-nickname-change')).dx -
          tester.getTopRight(key('profile-nickname-copy')).dx,
      greaterThanOrEqualTo(8),
    );
  });

  testWidgets('the popup says the nickname changes once a month', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(key('profile-nickname-change'));
    await tester.pumpAndSettle();
    expect(key('profile-nickname-field'), findsOneWidget);
    expect(find.text('닉네임은 한 달에 한 번만 바꿀 수 있어요'), findsOneWidget);
  });

  testWidgets('before the day, 변경 tells the day and opens nothing', (
    tester,
  ) async {
    await pump(tester, changeableAt: DateTime(2027, 1, 5));
    await tester.tap(key('profile-nickname-change'));
    await tester.pumpAndSettle();
    expect(find.text('닉네임은 1월 5일부터 바꿀 수 있어요'), findsOneWidget);
    expect(key('profile-nickname-field'), findsNothing);
  });

  testWidgets('after the day the popup opens', (tester) async {
    await pump(tester, changeableAt: DateTime(2026, 12, 1));
    await tester.tap(key('profile-nickname-change'));
    await tester.pumpAndSettle();
    expect(key('profile-nickname-field'), findsOneWidget);
  });

  testWidgets('a server answer of too soon closes the popup with the same '
      'notice', (tester) async {
    await pump(
      tester,
      onSave: (_) async => throw const ProfilePreferencesException(
        ProfilePreferencesOperation.updateDisplayName,
        cause: ApiFailure('display_name_change_too_soon'),
      ),
    );
    await tester.tap(key('profile-nickname-change'));
    await tester.pumpAndSettle();
    await tester.enterText(key('profile-nickname-field'), '새이름');
    await tester.pump();
    await tester.tap(key('profile-save-button'));
    await tester.pumpAndSettle();
    expect(key('profile-nickname-field'), findsNothing);
    expect(find.text('닉네임은 한 달에 한 번만 바꿀 수 있어요'), findsOneWidget);
  });
}
