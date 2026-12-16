import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/features/friends/presentation/widgets/social_ui.dart';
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
            onSaveNickname: (_) async => true,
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
}
