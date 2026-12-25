import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/features/profile/presentation/profile_screens.dart';
import 'package:soolgyul/src/features/friends/presentation/widgets/social_ui.dart';
import 'package:soolgyul/src/widgets/app_card.dart';
import 'package:soolgyul/src/widgets/main_tab_title.dart';
import 'package:soolgyul/src/widgets/app_ring.dart';

// The 내 정보 tab: its top (the tab's name and the profile row), and the
// rows of its three sections.

Widget _page({
  List<ProfileDestination>? went,
  String? photoUrl,
  String nickname = '민지',
}) => MaterialApp(
  theme: AppTheme.light,
  home: Scaffold(
    body: SafeArea(
      child: ProfileScreen(
        nickname: nickname,
        photoUrl: photoUrl,
        interests: const <DrinkType>{},
        onNavigate: (destination) => went?.add(destination),
        onSaveInterests: (_) async => true,
      ),
    ),
  ),
);

void main() {
  setUp(() {});

  Future<void> pump(
    WidgetTester tester, {
    List<ProfileDestination>? went,
    String? photoUrl,
  }) async {
    tester.view.physicalSize = const Size(402, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_page(went: went, photoUrl: photoUrl));
    await tester.pumpAndSettle();
  }

  final nickname = find.byKey(const ValueKey<String>('profile-nickname'));

  testWidgets('the top is the title 내 정보 and the profile row: a 60 face, '
      'the nickname, 프로필 편집 and an arrow; the row opens the profile '
      'page', (tester) async {
    final went = <ProfileDestination>[];
    await pump(tester, went: went);
    expect(find.byType(MainTabTitle), findsOneWidget);
    expect(find.text('내 정보'), findsOneWidget);
    expect(tester.widget<Text>(nickname).data, '민지');
    expect(find.text('프로필 편집'), findsOneWidget);
    expect(tester.getSize(find.byType(SocialAvatar)), const Size(60, 60));
    expect(
      tester.getTopLeft(find.text('내 정보')).dy,
      lessThan(tester.getTopLeft(nickname).dy),
    );
    expect(
      tester.getTopLeft(nickname).dy,
      lessThan(tester.getTopLeft(find.text('내 술 저장고')).dy),
    );
    expect(find.text('닉네임 변경'), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('profile-row')));
    await tester.pumpAndSettle();
    expect(went, [ProfileDestination.edit]);
  });

  testWidgets('a member with a photo has it in the row', (tester) async {
    await pump(tester, photoUrl: 'https://photos.test/me.jpg');
    final avatar = tester.widget<SocialAvatar>(find.byType(SocialAvatar));
    expect(avatar.photoUrl, 'https://photos.test/me.jpg');
  });

  testWidgets(
    'the first card holds 내 피드, 관심 주종 and 내 친구 관리, 관심 주종 opening its sheet; the '
    'drinks of interest are not drawn on the tab',
    (tester) async {
      await pump(tester);
      final account = find.byType(ProfileMenuList).first;
      expect(
        tester
            .widgetList<AppCardRow>(
              find.descendant(of: account, matching: find.byType(AppCardRow)),
            )
            .map((row) => row.title),
        ['내 피드', '관심 주종', '내 친구 관리'],
      );
      expect(find.textContaining('관심 주종이 없어요'), findsNothing);
      expect(find.byType(Wrap), findsNothing);

      await tester.tap(find.text('관심 주종'));
      await tester.pumpAndSettle();
      expect(find.text('관심 주종 설정'), findsOneWidget);
    },
  );

  testWidgets('what was saved stands side by side under the profile, then '
      'two cards of three rows', (tester) async {
    final went = <ProfileDestination>[];
    await pump(tester, went: went);
    final drawer = find.byType(ProfileDrawer);
    final tiles = <String>['내 술 저장고', '내 노트함', '나의 용어 사전'];
    final top = tester.getTopLeft(find.text(tiles.first)).dy;
    var right = 0.0;
    for (final name in tiles) {
      final tile = tester.getRect(find.text(name));
      expect(tile.top, top);
      expect(tile.left, greaterThan(right));
      right = tile.right;
    }
    expect(top, greaterThan(tester.getBottomLeft(nickname).dy));
    expect(
      tester.getTopLeft(find.text('내 피드')).dy,
      greaterThan(tester.getBottomLeft(drawer).dy),
    );
    final lists = find.byType(ProfileMenuList);
    expect(lists, findsNWidgets(2));
    final rows = find.descendant(of: lists, matching: find.byType(AppCardRow));
    expect(rows, findsNWidgets(6));
    for (final row in rows.evaluate()) {
      expect(row.size!.height, AppCardRow.height);
    }
    // One hairline fewer than the rows of each card.
    expect(
      find.descendant(of: lists, matching: find.byType(Divider)),
      findsNWidgets(4),
    );
    // Every entry has its own picture and shows no count.
    final pictures = <String>{
      for (final image in tester.widgetList<Image>(
        find.descendant(
          of: find.byType(ProfileScreen),
          matching: find.byType(Image),
        ),
      ))
        (image.image as AssetImage).assetName,
    };
    expect(pictures, hasLength(9));
    for (final gone in <String>['계정', '서랍', '설정 및 지원', '위시리스트', '—']) {
      expect(find.text(gone), findsNothing);
    }
    // Nothing on the tab loads, so nothing on it can fail to.
    expect(find.text('다시 시도'), findsNothing);
    expect(find.byType(AppRing), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey<String>('profile-favorite-drinks')),
    );
    expect(went, <ProfileDestination>[ProfileDestination.favoriteDrinks]);
  });

  testWidgets('the friends row is under 관심 주종', (tester) async {
    final went = <ProfileDestination>[];
    await pump(tester, went: went);
    final row = find.byKey(const ValueKey<String>('profile-friends'));
    await tester.ensureVisible(row);
    expect(
      tester.getTopLeft(find.text('내 친구 관리')).dy,
      greaterThan(tester.getTopLeft(find.text('관심 주종')).dy),
    );
    expect(
      tester.getTopLeft(find.text('내 친구 관리')).dy,
      lessThan(tester.getTopLeft(find.text('설정')).dy),
    );
    await tester.tap(row);
    expect(went, <ProfileDestination>[ProfileDestination.friends]);
  });

  testWidgets('the first card starts with 내 피드, above 관심 주종', (tester) async {
    final went = <ProfileDestination>[];
    await pump(tester, went: went);
    final row = find.byKey(const ValueKey<String>('profile-my-feed'));
    expect(row, findsOneWidget);
    expect(
      tester.getTopLeft(find.text('내 피드')).dy,
      lessThan(tester.getTopLeft(find.text('관심 주종')).dy),
    );
    expect(
      tester.getTopLeft(find.text('내 피드')).dy,
      greaterThan(tester.getTopLeft(find.text('나의 용어 사전')).dy),
    );
    await tester.tap(row);
    expect(went, <ProfileDestination>[ProfileDestination.myFeed]);
  });

  testWidgets('there is no 내 피드 관리 row', (tester) async {
    await pump(tester);
    expect(find.text('내 피드 관리'), findsNothing);
    expect(find.byKey(const ValueKey<String>('profile-feed')), findsNothing);
  });

  testWidgets('내 정보 ends at 문의하기 without business details', (tester) async {
    await pump(tester);
    expect(find.text('문의하기'), findsOneWidget);
    expect(find.textContaining('사업자등록번호'), findsNothing);
  });
}
