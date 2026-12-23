import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/design/app_tokens.dart';
import 'package:soolgyul/src/features/profile/presentation/profile_screens.dart';
import 'package:soolgyul/src/features/friends/presentation/widgets/social_ui.dart';
import 'package:soolgyul/src/widgets/app_list_row.dart';
import 'package:soolgyul/src/widgets/business_info_footer.dart';
import 'package:soolgyul/src/widgets/main_tab_title.dart';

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

  testWidgets('the top is the title 내 정보 and the profile row: a 64 face, '
      'the nickname, 프로필 편집 and an arrow; the row opens the profile '
      'page', (tester) async {
    final went = <ProfileDestination>[];
    await pump(tester, went: went);
    expect(find.byType(MainTabTitle), findsOneWidget);
    expect(find.text('내 정보'), findsOneWidget);
    expect(tester.widget<Text>(nickname).data, '민지');
    expect(find.text('프로필 편집'), findsOneWidget);
    expect(tester.getSize(find.byType(SocialAvatar)), const Size(64, 64));
    expect(
      tester.getTopLeft(find.text('내 정보')).dy,
      lessThan(tester.getTopLeft(nickname).dy),
    );
    expect(
      tester.getTopLeft(nickname).dy,
      lessThan(tester.getTopLeft(find.text('계정')).dy),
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

  testWidgets('계정 holds 내 피드, 관심 주종 and 내 친구 관리, 관심 주종 opening its sheet; the '
      'drinks of interest are not drawn on the tab', (tester) async {
    await pump(tester);
    final account = find.byType(ProfileMenuList).first;
    expect(
      tester
          .widgetList<AppListRow>(
            find.descendant(of: account, matching: find.byType(AppListRow)),
          )
          .map((row) => row.title),
      ['내 피드', '관심 주종', '내 친구 관리'],
    );
    expect(find.textContaining('관심 주종이 없어요'), findsNothing);
    expect(find.byType(Wrap), findsNothing);

    await tester.tap(find.text('관심 주종'));
    await tester.pumpAndSettle();
    expect(find.text('관심 주종 설정'), findsOneWidget);
  });

  testWidgets('the names of the three parts are small, and a line parts the '
      'rows of a part from the icon\'s left edge to the arrow\'s right', (
    tester,
  ) async {
    await pump(tester);
    for (final name in ['계정', '서랍', '설정 및 지원']) {
      expect(tester.widget<Text>(find.text(name)).style?.fontSize, 14);
    }
    final lists = find.byType(ProfileMenuList);
    final lines = find.descendant(
      of: lists,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is ColoredBox && widget.color == AppColors.borderStrong,
      ),
    );
    // One fewer than the rows of each part: 2, 2 and 2.
    expect(lines, findsNWidgets(6));
    final icon = find.descendant(of: lists, matching: find.byType(Image)).first;
    for (final line in lines.evaluate()) {
      // The lines are one constant widget, so each is found by its place.
      final rect = tester.getRect(
        find.byElementPredicate((element) => element == line),
      );
      expect(rect.left, tester.getTopLeft(icon).dx);
      expect(rect.right, tester.getRect(lists.first).right);
    }
  });

  testWidgets('the rows of 계정, 서랍 and 설정 및 지원 lead with the icon alone, '
      'no disc behind it, in one column at the row\'s own height, and show '
      'no count', (tester) async {
    await pump(tester);
    final panels = find.byType(ProfileMenuList);
    expect(panels, findsNWidgets(3));
    expect(
      find.descendant(of: panels, matching: find.byType(CircleAvatar)),
      findsNothing,
    );
    final icons = find.descendant(of: panels, matching: find.byType(Image));
    // Three rows of 계정, three of 서랍 and three of 설정 및 지원. 내 친구
    // 관리 has the picture the nickname row had.
    expect(icons, findsNWidgets(9));
    expect(
      tester
          .widgetList<Image>(icons)
          .map((icon) => (icon.image as AssetImage).assetName)
          .toSet(),
      hasLength(9),
    );
    for (final icon in tester.widgetList<Image>(icons)) {
      expect((icon.width, icon.height), (28, 28));
    }
    expect({
      for (final element in icons.evaluate())
        tester.getTopLeft(find.byWidget(element.widget)).dx,
    }, hasLength(1));
    // A row is its icon, its name and the arrow: one text each, no number
    // and no placeholder for one.
    final rows = find.descendant(of: panels, matching: find.byType(AppListRow));
    expect(rows, findsNWidgets(9));
    expect(
      find.descendant(of: panels, matching: find.byType(Text)),
      findsNWidgets(9),
    );
    expect(find.text('—'), findsNothing);
    // 서랍 keeps bottles and terms; posts and cards are not kept there.
    expect(find.text('저장한 이야기'), findsNothing);
    expect(find.text('보관한 술결 카드'), findsNothing);
    for (final name in ['내 술 저장고', '내 노트함', '나의 용어 사전']) {
      final row = find.ancestor(
        of: find.text(name),
        matching: find.byType(AppListRow),
      );
      expect(tester.getSize(row).height, AppSizes.menuRowHeight, reason: name);
    }
    // The rows keep their height, and the last one is 문의하기.
    for (final name in ['설정', '문의하기']) {
      final row = find.ancestor(
        of: find.text(name),
        matching: find.byType(AppListRow),
      );
      expect(tester.getSize(row).height, AppSizes.menuRowHeight, reason: name);
    }
    expect(find.text('고객지원 및 문의'), findsNothing);
    // Nothing on the tab loads, so nothing on it can fail to.
    expect(find.text('기록을 불러오지 못했어요.'), findsNothing);
    expect(find.text('다시 시도'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('서랍 has 내 술 저장고, with 내 노트함 right under '
      'it that opens its own screen', (tester) async {
    final went = <ProfileDestination>[];
    await pump(tester, went: went);
    expect(find.text('위시리스트'), findsNothing);
    final wishlist = tester.getTopLeft(find.text('내 술 저장고'));
    final favorites = find.text('내 노트함');
    expect(favorites, findsOneWidget);
    expect(tester.getTopLeft(favorites).dy, greaterThan(wishlist.dy));
    expect(
      tester.getTopLeft(find.text('나의 용어 사전')).dy,
      greaterThan(tester.getTopLeft(favorites).dy),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('profile-favorite-drinks')),
    );
    expect(went, <ProfileDestination>[ProfileDestination.favoriteDrinks]);
  });

  testWidgets('계정 has the friends row under 관심 주종', (tester) async {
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
      lessThan(tester.getTopLeft(find.text('서랍')).dy),
    );
    await tester.tap(row);
    expect(went, <ProfileDestination>[ProfileDestination.friends]);
  });

  testWidgets('계정 starts with the 내 피드 row, above 관심 주종', (tester) async {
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
      greaterThan(tester.getTopLeft(find.text('계정')).dy),
    );
    await tester.tap(row);
    expect(went, <ProfileDestination>[ProfileDestination.myFeed]);
  });

  testWidgets('서랍 has no 내 피드 관리 row', (tester) async {
    await pump(tester);
    expect(find.text('내 피드 관리'), findsNothing);
    expect(find.byKey(const ValueKey<String>('profile-feed')), findsNothing);
  });

  testWidgets('the tab ends with the business info footer, under 문의하기', (
    tester,
  ) async {
    await pump(tester);
    final footer = find.byKey(const ValueKey<String>('business-info-footer'));
    expect(footer, findsOneWidget);
    expect(find.text(BusinessInfoFooter.businessLine), findsOneWidget);
    expect(find.text(BusinessInfoFooter.emailLine), findsOneWidget);
    expect(find.text('핏클 · 대표자 송시호 · 사업자등록번호 445-14-02979'), findsOneWidget);
    expect(find.text('이메일 fitkle.official@gmail.com'), findsOneWidget);
    expect(
      tester.getTopLeft(footer).dy,
      greaterThan(tester.getBottomLeft(find.text('문의하기')).dy),
    );
  });
}
