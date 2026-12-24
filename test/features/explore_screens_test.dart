import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/kept_first.dart';
import 'package:soolgyul/src/design/app_tokens.dart';
import 'package:soolgyul/src/design/social_tokens.dart';
import 'package:soolgyul/src/features/editorial/data/editorial_article_gateway.dart';
import 'package:soolgyul/src/features/editorial/data/editorial_article.dart';
import 'package:soolgyul/src/features/explore/presentation/explore_screens.dart';
import 'package:soolgyul/src/features/explore/presentation/widgets/explore_feed_widgets.dart';
import 'package:soolgyul/src/widgets/app_filter_chip.dart';
import 'package:soolgyul/src/widgets/app_page_indicator.dart';

import '../support/app_test_harness.dart';

Finder tag(ExploreTag value) =>
    find.byKey(ValueKey<String>('explore-tag-${value.name}'));

Future<void> tapTag(WidgetTester tester, ExploreTag value) async {
  await tester.ensureVisible(tag(value));
  await tester.tap(tag(value));
  await tester.pumpAndSettle();
}

Finder card(EditorialArticle article) =>
    find.byKey(ValueKey<String>('explore-article-${article.id}'));

/// Covers and card pages are portrait 3:4, like Instagram's.
Matcher get isThreeByFour => predicate<Size>(
  (size) => (size.width / size.height - 3 / 4).abs() < 0.01,
  'a 3:4 portrait box',
);

void main() {
  testWidgets('every post of the feed is its cover in the grid', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      ExploreScreen(
        gateway: _FakeEditorialGateway(_posts),
        onOpenArticle: (_) {},
      ),
    );
    await tester.pumpAndSettle();

    // The tab is called 피드, at the top left over the hashtags.
    expect(find.text('피드'), findsOneWidget);
    expect(find.text('탐색'), findsNothing);
    expect(
      tester.getBottomLeft(find.text('피드')).dy,
      lessThan(tester.getTopLeft(tag(ExploreTag.values.first)).dy),
    );
    for (final value in ExploreTag.values) {
      expect(tag(value), findsOneWidget);
    }
    for (final post in _posts) {
      expect(card(post), findsOneWidget);
      expect(tester.getSize(card(post)), isThreeByFour);
      // The card is the cover alone; none of the text shows.
      expect(find.textContaining(post.body), findsNothing);
    }
    expect(find.byType(AppPageIndicator), findsNothing);
  });

  testWidgets('a hashtag keeps its drink; tapping it again shows all', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      ExploreScreen(
        gateway: _FakeEditorialGateway(_posts),
        onOpenArticle: (_) {},
      ),
    );
    await tester.pumpAndSettle();

    await tapTag(tester, ExploreTag.whisky);
    expect(card(_whiskyGlass), findsOneWidget);
    expect(card(_dry), findsOneWidget);
    expect(card(_sakeTemperature), findsNothing);
    // A post that names no 주종 suits every reader, under every chip.
    expect(card(_naturalWine), findsOneWidget);

    await tapTag(tester, ExploreTag.whisky);
    expect(card(_sakeTemperature), findsOneWidget);
    expect(card(_naturalWine), findsOneWidget);

    await tapTag(tester, ExploreTag.koreanTraditional);
    expect(card(_naturalWine), findsOneWidget);
    expect(card(_whiskyGlass), findsNothing);
  });

  testWidgets('the feed starts on the chip it is first given, then keeps '
      'the reader\'s own', (tester) async {
    Widget feed(ExploreTag? firstTag) => ExploreScreen(
      gateway: _FakeEditorialGateway(_posts),
      firstTag: firstTag,
      onOpenArticle: (_) {},
    );
    await pumpTestScreen(tester, feed(ExploreTag.sake));
    await tester.pumpAndSettle();
    expect(tester.widget<AppFilterChip>(tag(ExploreTag.sake)).selected, isTrue);
    expect(card(_sakeTemperature), findsOneWidget);
    expect(card(_whiskyGlass), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('explore-tag-all')));
    await tester.pumpAndSettle();
    expect(card(_whiskyGlass), findsOneWidget);
    // Given another later, the screen keeps what the reader chose.
    await pumpTestScreen(tester, feed(ExploreTag.wine));
    await tester.pumpAndSettle();
    expect(
      tester.widget<AppFilterChip>(tag(ExploreTag.wine)).selected,
      isFalse,
    );
    expect(card(_whiskyGlass), findsOneWidget);
  });

  testWidgets('a 주종 with no post of its own says so', (tester) async {
    await pumpTestScreen(
      tester,
      ExploreScreen(
        gateway: _FakeEditorialGateway(<EditorialArticle>[_whiskyGlass]),
        onOpenArticle: (_) {},
      ),
    );
    await tester.pumpAndSettle();
    await tapTag(tester, ExploreTag.koreanTraditional);
    expect(find.text('선택한 주종에 등록된 이야기가 없어요.'), findsOneWidget);
  });

  testWidgets('a screen reader names each cover by its post', (tester) async {
    final handle = tester.ensureSemantics();
    final photosOnly = _post(
      '07',
      '',
      interests: const <String>['whisky', 'wine'],
      photos: 1,
    );
    await pumpTestScreen(
      tester,
      ExploreScreen(
        gateway: _FakeEditorialGateway(<EditorialArticle>[
          _whiskyGlass,
          photosOnly,
        ]),
        onOpenArticle: (_) {},
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(card(_whiskyGlass)),
      matchesSemantics(
        label: '같은 위스키도 잔에 따라 맛이 달라져요',
        hint: '이야기 열기',
        isButton: true,
        hasTapAction: true,
      ),
    );
    expect(find.bySemanticsLabel('8월 18일에 올린 와인, 위스키 이야기'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a cover is read with its photo\'s description, when it has '
      'one', (tester) async {
    final handle = tester.ensureSemantics();
    final described = _post(
      '08',
      '',
      interests: const <String>['whisky'],
      photos: 2,
      altTexts: const <String?>['  튤립 잔에 담긴 위스키  ', '두 번째 사진'],
    );
    final titled = _post(
      '09',
      '같은 위스키도 잔에 따라 맛이 달라져요',
      interests: const <String>['whisky'],
      photos: 1,
      altTexts: const <String?>['튤립 잔'],
    );
    final blank = _post(
      '10',
      '',
      interests: const <String>['wine'],
      photos: 2,
      altTexts: const <String?>['  ', '두 번째 사진'],
    );
    await pumpTestScreen(
      tester,
      ExploreScreen(
        gateway: _FakeEditorialGateway(<EditorialArticle>[
          described,
          titled,
          blank,
        ]),
        onOpenArticle: (_) {},
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel('8월 18일에 올린 위스키 이야기. 튤립 잔에 담긴 위스키'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('같은 위스키도 잔에 따라 맛이 달라져요. 튤립 잔'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('8월 18일에 올린 와인 이야기'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a post withdrawn since the list was read does not open and '
      'leaves the list', (tester) async {
    final gateway = _CheckingGateway(_posts)..withdrawn.add(_dry.id);
    final opened = <String>[];
    await pumpTestScreen(
      tester,
      ExploreScreen(
        gateway: gateway,
        onOpenArticle: (article) => opened.add(article.id),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(card(_dry));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    expect(find.text('내려간 이야기라 열 수 없어요.'), findsOneWidget);
    expect(card(_dry), findsNothing);

    await tester.tap(card(_whiskyGlass));
    await tester.pumpAndSettle();
    expect(opened, <String>[_whiskyGlass.id]);
  });

  testWidgets('a post that cannot be asked after opens all the same', (
    tester,
  ) async {
    final gateway = _CheckingGateway(_posts)..offline = true;
    final opened = <String>[];
    await pumpTestScreen(
      tester,
      ExploreScreen(
        gateway: gateway,
        onOpenArticle: (article) => opened.add(article.id),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(card(_dry));
    await tester.pumpAndSettle();
    expect(opened, <String>[_dry.id]);
  });

  testWidgets('the chips read as over 나의 용어 사전: 전체 first, then the 주종', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      ExploreScreen(
        gateway: _FakeEditorialGateway(_posts),
        onOpenArticle: (_) {},
      ),
    );
    await tester.pumpAndSettle();

    final all = find.byKey(const ValueKey<String>('explore-tag-all'));
    expect(find.descendant(of: all, matching: find.text('전체')), findsOneWidget);
    expect(tester.widget<AppFilterChip>(all).selected, isTrue);
    // Plain 주종 names, not hashtags; the row starts at the page's gutter.
    for (final value in ExploreTag.values) {
      expect(
        find.descendant(of: tag(value), matching: find.text(value.label)),
        findsOneWidget,
      );
    }
    expect(tester.getTopLeft(all).dx, SocialLayout.pageX);
    expect(
      tester.getTopLeft(tag(ExploreTag.values.first)).dx -
          tester.getTopRight(all).dx,
      AppSpacing.s6,
    );

    await tapTag(tester, ExploreTag.whisky);
    expect(tester.widget<AppFilterChip>(all).selected, isFalse);
    expect(card(_sakeTemperature), findsNothing);

    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(tester.widget<AppFilterChip>(all).selected, isTrue);
    expect(card(_sakeTemperature), findsOneWidget);
  });

  testWidgets('a hashtag takes a tap down to a tap target from its top', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      ExploreScreen(
        gateway: _FakeEditorialGateway(_posts),
        onOpenArticle: (_) {},
      ),
    );
    await tester.pumpAndSettle();
    final chip = tester.getRect(tag(ExploreTag.whisky));
    expect(chip.height, 34);

    await tester.tapAt(Offset(chip.center.dx, chip.top + 43));
    await tester.pumpAndSettle();
    expect(card(_whiskyGlass), findsOneWidget);
    expect(card(_sakeTemperature), findsNothing);
  });

  testWidgets('a pull asks the server now, past a list read a while ago', (
    tester,
  ) async {
    final gateway = _RecentReadGateway(<EditorialArticle>[_whiskyGlass]);
    await pumpTestScreen(
      tester,
      ExploreScreen(gateway: gateway, onOpenArticle: (_) {}),
    );
    await tester.pumpAndSettle();
    expect(gateway.rereads, 0);
    expect(card(_dry), findsNothing);

    // An editor has published since; the read kept would not show it.
    gateway.atServer = <EditorialArticle>[_whiskyGlass, _dry];
    await tester.fling(card(_whiskyGlass), const Offset(0, 320), 1200);
    await tester.pumpAndSettle();
    expect(gateway.rereads, 1);
    expect(card(_dry), findsOneWidget);
  });

  testWidgets('tapping a card opens that post', (tester) async {
    final opened = <String>[];
    await pumpTestScreen(
      tester,
      ExploreScreen(
        gateway: _FakeEditorialGateway(_posts),
        onOpenArticle: (article) => opened.add(article.id),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(card(_whiskyGlass));
    await tester.tap(card(_dry));
    expect(opened, <String>[_whiskyGlass.id, _dry.id]);
  });

  testWidgets('a failed load offers a retry', (tester) async {
    final gateway = _FakeEditorialGateway(_posts, failFirst: true);
    await pumpTestScreen(
      tester,
      ExploreScreen(gateway: gateway, onOpenArticle: (_) {}),
    );
    await tester.pumpAndSettle();

    expect(find.text('이야기를 불러오지 못했어요'), findsOneWidget);
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(card(_dry), findsOneWidget);
  });

  testWidgets('offline, the kept posts replace a failure that came first', (
    tester,
  ) async {
    final gateway = _KeepingGateway(_posts)..failFirst = true;
    await pumpTestScreen(
      tester,
      ExploreScreen(gateway: gateway, onOpenArticle: (_) {}),
    );
    await tester.pumpAndSettle();
    expect(find.text('이야기를 불러오지 못했어요'), findsOneWidget);

    gateway.keptPosts.complete(<EditorialArticle>[_dry]);
    await tester.pumpAndSettle();
    expect(find.text('이야기를 불러오지 못했어요'), findsNothing);
    expect(card(_dry), findsOneWidget);
  });

  testWidgets('editorial detail renders the post and its hashtags alone', (
    tester,
  ) async {
    await pumpTestScreen(tester, EditorialArticleDetailScreen(article: _dry));
    await tester.pumpAndSettle();

    expect(find.textContaining(_dry.body), findsOneWidget);
    expect(find.text('#위스키'), findsOneWidget);
    // No other posts are listed under it.
    expect(find.byType(ExploreArticleCard), findsNothing);
  });

  testWidgets('a screen reader hears each photo with its place, once', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final cards = _post('98', '', interests: const <String>['wine'], photos: 3);
    await pumpTestScreen(tester, EditorialArticleDetailScreen(article: cards));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('사진 3장 중 1번째'), findsOneWidget);
    expect(find.bySemanticsLabel('1/3'), findsNothing);
    expect(find.bySemanticsLabel('1 / 3'), findsNothing);
    expect(find.bySemanticsLabel('1번째 페이지'), findsNothing);

    await pumpTestScreen(
      tester,
      EditorialArticleDetailScreen(article: _article),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('사진'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a photo with a description is read with it, never shown', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final cards = _post(
      '97',
      '',
      interests: const <String>['wine'],
      photos: 3,
      altTexts: const <String?>['잔에 따라 달라지는 위스키의 향', null, '  '],
    );
    await pumpTestScreen(tester, EditorialArticleDetailScreen(article: cards));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('사진 1/3. 잔에 따라 달라지는 위스키의 향'), findsOneWidget);
    expect(find.text('잔에 따라 달라지는 위스키의 향'), findsNothing);
    handle.dispose();
  });

  test('a photo without a description is read by its place alone', () {
    expect(
      editorialPhotoSemanticsLabel(index: 1, count: 3, altText: '  '),
      '사진 3장 중 2번째',
    );
    expect(
      editorialPhotoSemanticsLabel(index: 1, count: 3, altText: '잔 모양'),
      '사진 2/3. 잔 모양',
    );
    expect(editorialPhotoSemanticsLabel(index: 0, count: 1), '사진');
    expect(
      editorialPhotoSemanticsLabel(index: 0, count: 1, altText: '잔 모양'),
      '사진. 잔 모양',
    );
  });

  testWidgets('a post that names no 주종 shows no hashtag of its own', (
    tester,
  ) async {
    await pumpTestScreen(
      tester,
      EditorialArticleDetailScreen(article: _naturalWine),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('#'), findsNothing);
  });

  testWidgets('the card viewer counts pages only when there are several', (
    tester,
  ) async {
    final cards = _post(
      '98',
      '카드뉴스 본문',
      interests: const <String>['wine'],
      photos: 3,
    );
    await pumpTestScreen(tester, EditorialArticleDetailScreen(article: cards));
    await tester.pumpAndSettle();

    expect(find.text('1/3'), findsOneWidget);
    expect(
      tester.getSize(
        find.byKey(const ValueKey<String>('editorial-article-gallery')),
      ),
      isThreeByFour,
    );
    expect(find.byType(AppPageIndicator), findsOneWidget);
    await tester.drag(
      find.byKey(const ValueKey<String>('editorial-article-gallery')),
      const Offset(-400, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('2/3'), findsOneWidget);

    await pumpTestScreen(tester, EditorialArticleDetailScreen(article: _dry));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('editorial-article-counter')),
      findsNothing,
    );
    expect(find.byType(AppPageIndicator), findsNothing);
  });

  group('published articles from the gateway', () {
    testWidgets('post detail shows the body and hashtags', (tester) async {
      await pumpTestScreen(
        tester,
        EditorialArticleDetailScreen(article: _article),
      );
      await tester.pumpAndSettle();

      expect(find.text('#와인'), findsOneWidget);
      expect(find.textContaining('산미는 이런 느낌이에요'), findsOneWidget);
      expect(find.textContaining('레몬처럼 상큼했어요'), findsOneWidget);
      expect(find.textContaining('읽는 시간'), findsNothing);
    });
  });
}

EditorialArticle _post(
  String id,
  String body, {
  required List<String> interests,
  int photos = 0,
  List<String?> altTexts = const <String?>[],
}) => EditorialArticle(
  id: '72000000-0000-4000-8000-0000000000$id',
  body: body,
  publishedAt: DateTime(2026, 8, 18),
  mediaAssets: <EditorialMediaAsset>[
    for (var index = 0; index < photos; index++)
      EditorialMediaAsset(
        id: '73000000-0000-4000-8000-0000000000$id$index',
        assetPath: 'assets/images/login/login_hero.png',
        sortOrder: index,
        altText: index < altTexts.length ? altTexts[index] : null,
      ),
  ],
  interestKeys: interests,
);

final _whiskyGlass = _post(
  '01',
  '같은 위스키도 잔에 따라 맛이 달라져요',
  interests: const <String>['whisky'],
);
final _naturalWineTrend = _post(
  '02',
  '요즘 내추럴 와인이 주목받는 이유',
  interests: const <String>['wine'],
);
final _dry = _post(
  '03',
  '드라이하다는 건 단맛이 적고 깔끔하게 끝나는 느낌이에요',
  interests: const <String>['whisky'],
);
final _sakeTemperature = _post(
  '04',
  '사케는 온도에 따라 맛이 달라져요',
  interests: const <String>['sake'],
);
final _naturalWine = _post(
  '05',
  '집에서 즐기기 좋은 가벼운 한 잔',
  interests: const <String>[],
);
final _posts = <EditorialArticle>[
  _whiskyGlass,
  _naturalWineTrend,
  _dry,
  _sakeTemperature,
  _naturalWine,
];
final _article = _post(
  '06',
  '산미는 이런 느낌이에요\n\n레몬처럼 상큼했어요',
  interests: const <String>['wine'],
  photos: 1,
);

/// Fails or answers like [_FakeEditorialGateway], and gives the phone's kept
/// copy only when [keptPosts] completes.
class _KeepingGateway extends _FakeEditorialGateway
    implements KeepsLast<List<EditorialArticle>> {
  _KeepingGateway(super.published);

  final keptPosts = Completer<List<EditorialArticle>?>();

  @override
  Future<List<EditorialArticle>?> kept() => keptPosts.future;
}

/// Keeps answering with its first read, as the real gateway does for a
/// while, unless it is told to read again.
class _RecentReadGateway extends _FakeEditorialGateway
    implements RereadsPublishedArticles {
  _RecentReadGateway(super.published) : atServer = published;

  List<EditorialArticle> atServer;
  int rereads = 0;

  @override
  Future<List<EditorialArticle>> rereadPublishedArticles() async {
    rereads++;
    return atServer;
  }
}

/// Answers whether a post is still published, as the real gateway asks the
/// server before a cover opens.
class _CheckingGateway extends _FakeEditorialGateway
    implements ChecksPublishedArticle {
  _CheckingGateway(super.published);

  final withdrawn = <String>{};
  bool offline = false;

  @override
  Future<bool> isPublished(String articleId) async {
    if (offline) throw StateError('offline');
    return !withdrawn.contains(articleId);
  }
}

class _FakeEditorialGateway implements EditorialArticleGateway {
  _FakeEditorialGateway(this.published, {this.failFirst = false});

  final List<EditorialArticle> published;
  bool failFirst;

  @override
  Future<List<EditorialArticle>> fetchPublishedArticles() async {
    if (failFirst) {
      failFirst = false;
      throw const EditorialArticleGatewayException();
    }
    return published;
  }
}
