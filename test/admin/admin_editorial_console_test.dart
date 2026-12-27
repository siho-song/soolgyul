import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/admin/admin_app.dart';
import 'package:soolgyul/src/admin/data/admin_editorial_gateway.dart';
import 'package:soolgyul/src/admin/admin_editorial_models.dart';
import 'package:soolgyul/src/admin/presentation/admin_article_editor.dart';
import 'package:soolgyul/src/admin/presentation/admin_dropped_file.dart';
import 'package:soolgyul/src/admin/presentation/admin_dashboard_screen.dart';
import 'package:soolgyul/src/features/editorial/data/editorial_article.dart';
import 'package:soolgyul/src/features/explore/presentation/widgets/explore_feed_widgets.dart';
import 'package:soolgyul/src/widgets/app_bottom_nav.dart';

void main() {
  testWidgets('signed-out administrator signs in with id and password', (
    tester,
  ) async {
    final gateway = _FakeAdminGateway(session: null, bootstrap: null);

    await tester.pumpWidget(AdminApp(gateway: gateway));
    await tester.pumpAndSettle();

    expect(find.text('술결 관리자'), findsOneWidget);
    expect(find.text('카카오로 로그인'), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('admin-login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('아이디와 비밀번호를 입력해 주세요.'), findsOneWidget);
    expect(gateway.signIns, isEmpty);

    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-login-id')),
      ' Editor ',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-login-password')),
      'secret',
    );
    await tester.tap(find.byKey(const ValueKey<String>('admin-login-submit')));
    await tester.pumpAndSettle();

    expect(gateway.signIns, <(String, String)>[('Editor', 'secret')]);
    expect(
      find.byKey(const ValueKey<String>('admin-login-error')),
      findsNothing,
    );
  });

  testWidgets('wrong id or password is named on the login card', (
    tester,
  ) async {
    final gateway = _FakeAdminGateway(
      session: null,
      bootstrap: null,
      signInFailure: const AdminEditorialException(
        AdminEditorialOperation.signIn,
        AdminEditorialException.invalidCredentials,
      ),
    );

    await tester.pumpWidget(AdminApp(gateway: gateway));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-login-id')),
      'editor',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-login-password')),
      'wrong',
    );
    await tester.tap(find.byKey(const ValueKey<String>('admin-login-submit')));
    await tester.pumpAndSettle();

    expect(find.text('아이디 또는 비밀번호가 맞지 않습니다.'), findsOneWidget);
  });

  testWidgets('authenticated account without a role is denied', (tester) async {
    final gateway = _FakeAdminGateway(session: _session, bootstrap: null);

    await tester.pumpWidget(AdminApp(gateway: gateway));
    await tester.pumpAndSettle();

    expect(find.text('관리자 권한이 없습니다'), findsOneWidget);
  });

  testWidgets('the list counts posts by status, filters them and opens one', (
    tester,
  ) async {
    final gateway = await _pumpDashboard(
      tester,
      AdminRole.admin,
      articles: <AdminEditorialArticle>[_article, _published],
    );

    expect(find.text('게시글'), findsWidgets);
    expect(_row(_article.id), findsOneWidget);
    expect(_row(_published.id), findsOneWidget);
    expect(find.text('(사진만 있는 글)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('admin-stat-발행')));
    await tester.pumpAndSettle();
    expect(_row(_article.id), findsNothing);
    expect(_row(_published.id), findsOneWidget);
    expect(find.text('발행 1개'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('admin-stat-전체')));
    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-list-search')),
      '산미',
    );
    await tester.pumpAndSettle();
    expect(_row(_article.id), findsOneWidget);
    expect(_row(_published.id), findsNothing);

    await tester.tap(_row(_article.id));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('admin-save-article')),
      findsOneWidget,
    );
    expect(gateway.savedDrafts, isEmpty);
  });

  testWidgets('drafts picked in order publish in that order', (tester) async {
    final gateway = await _pumpDashboard(
      tester,
      AdminRole.admin,
      articles: <AdminEditorialArticle>[
        _article,
        _articleWithPhotos,
        _otherWithPhotos,
        _published,
      ],
    );

    await tester.tap(find.byKey(const ValueKey<String>('admin-pick-publish')));
    await tester.pumpAndSettle();
    expect(find.text('발행할 글을 순서대로 눌러요'), findsOneWidget);
    // A published post, or one without photos, cannot be picked.
    expect(
      find.byKey(ValueKey<String>('admin-pick-${_published.id}')),
      findsNothing,
    );
    expect(
      find.byKey(ValueKey<String>('admin-pick-${_article.id}')),
      findsNothing,
    );

    // Picked second-then-first; the numbers show the order.
    await tester.tap(_row(_articleWithPhotos.id));
    await tester.pumpAndSettle();
    await tester.tap(_row(_otherWithPhotos.id));
    await tester.pumpAndSettle();
    expect(find.text('2개 고름 · 누른 순서대로 발행돼요'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(ValueKey<String>('admin-pick-${_articleWithPhotos.id}')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(ValueKey<String>('admin-pick-${_otherWithPhotos.id}')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey<String>('admin-publish-picked')),
    );
    await tester.pumpAndSettle();
    expect(find.text('2개를 발행할까요?'), findsOneWidget);
    expect(
      find.textContaining('1. ${_articleWithPhotos.label}'),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('admin-confirm-publish-picked')),
    );
    await tester.pumpAndSettle();

    expect(gateway.statusChanges, <(String, AdminArticleStatus)>[
      (_articleWithPhotos.id, AdminArticleStatus.published),
      (_otherWithPhotos.id, AdminArticleStatus.published),
    ]);
    expect(find.text('2개를 고른 순서대로 발행했습니다.'), findsOneWidget);
    // Picking mode is over; rows open again.
    expect(
      find.byKey(const ValueKey<String>('admin-pick-publish')),
      findsOneWidget,
    );
  });

  testWidgets('an editor has no pick-and-publish mode', (tester) async {
    await _pumpDashboard(tester, AdminRole.editor);
    expect(
      find.byKey(const ValueKey<String>('admin-pick-publish')),
      findsNothing,
    );
  });

  testWidgets('a post can be previewed from the list', (tester) async {
    await _pumpDashboard(tester, AdminRole.admin);

    await tester.tap(
      find.byKey(ValueKey<String>('admin-preview-${_article.id}')),
    );
    await tester.pumpAndSettle();

    // The post page is the app's own article screen.
    expect(find.text('#와인'), findsOneWidget);
    expect(find.text(_article.body), findsOneWidget);

    await tester.tap(find.text('피드 탭'));
    await tester.pumpAndSettle();

    // The explore page is the app's own feed with this post on it.
    expect(
      find.byKey(const ValueKey<String>('explore-tag-row')),
      findsOneWidget,
    );
    expect(find.byType(ExploreArticleCard), findsOneWidget);
    expect(find.byType(AppBottomNav), findsOneWidget);
  });

  testWidgets('a post without interests is previewed on the feed too', (
    tester,
  ) async {
    await _pumpDashboard(
      tester,
      AdminRole.admin,
      articles: <AdminEditorialArticle>[_published],
    );

    await tester.tap(
      find.byKey(ValueKey<String>('admin-preview-${_published.id}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('피드 탭'));
    await tester.pumpAndSettle();

    expect(find.byType(ExploreArticleCard), findsOneWidget);
  });

  testWidgets('admin can edit, save, and is back on the list', (tester) async {
    final gateway = await _pumpDashboard(tester, AdminRole.admin);
    await _openEditor(tester, _article.id);

    expect(
      find.byKey(const ValueKey<String>('admin-save-article')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('admin-publish-article')),
      findsOneWidget,
    );
    expect(find.text('수정 2026.08.18'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('admin-body')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('admin-dirty')), findsNothing);

    final instagram = find.byKey(const ValueKey<String>('admin-instagram-url'));
    await tester.scrollUntilVisible(
      instagram,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(instagram, 'https://www.instagram.com/p/ABC123/');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('admin-dirty')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('admin-save-article')));
    await tester.pumpAndSettle();

    expect(gateway.savedDrafts, hasLength(1));
    final saved = gateway.savedDrafts.single;
    expect(saved.id, _article.id);
    expect(saved.body, _article.body);
    expect(saved.instagramUrl, 'https://www.instagram.com/p/ABC123/');
    expect(saved.interestKeys, <String>{'wine'});
    // Saving is done, so the list is back with the post in it.
    expect(find.text('저장했습니다.'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('admin-save-article')),
      findsNothing,
    );
    expect(_row(_article.id), findsOneWidget);
  });

  testWidgets('publishing from the editor returns to the list', (tester) async {
    final gateway = await _pumpDashboard(
      tester,
      AdminRole.admin,
      articles: <AdminEditorialArticle>[_articleWithPhotos],
    );
    await _openEditor(tester, _articleWithPhotos.id);

    await tester.tap(
      find.byKey(const ValueKey<String>('admin-publish-article')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('admin-confirm-status')),
    );
    await tester.pumpAndSettle();

    expect(gateway.statusChanges, <(String, AdminArticleStatus)>[
      (_articleWithPhotos.id, AdminArticleStatus.published),
    ]);
    expect(find.text('발행했습니다.'), findsOneWidget);
    expect(_row(_articleWithPhotos.id), findsOneWidget);
  });

  testWidgets('a post without photos cannot be published', (tester) async {
    await _pumpDashboard(tester, AdminRole.admin);

    // From the list: the menu names why instead of offering 발행.
    await tester.tap(find.byKey(ValueKey<String>('admin-menu-${_article.id}')));
    await tester.pumpAndSettle();
    final item = tester.widget<PopupMenuItem<AdminArticleStatus>>(
      find.byKey(ValueKey<String>('admin-menu-publish-${_article.id}')),
    );
    expect(item.enabled, isFalse);
    expect(find.text('사진을 한 장 이상 올려야 발행할 수 있어요.'), findsOneWidget);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    // From the editor: 발행 is greyed out with the same reason.
    await _openEditor(tester, _article.id);
    final publish = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey<String>('admin-publish-article')),
    );
    expect(publish.onPressed, isNull);
    expect(find.byTooltip('사진을 한 장 이상 올려야 발행할 수 있어요.'), findsOneWidget);
  });

  testWidgets('publishing from the list asks first, as the editor does', (
    tester,
  ) async {
    final gateway = await _pumpDashboard(
      tester,
      AdminRole.admin,
      articles: <AdminEditorialArticle>[_articleWithPhotos],
    );
    Future<void> choosePublish() async {
      await tester.tap(
        find.byKey(ValueKey<String>('admin-menu-${_articleWithPhotos.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(
          ValueKey<String>('admin-menu-publish-${_articleWithPhotos.id}'),
        ),
      );
      await tester.pumpAndSettle();
    }

    await choosePublish();
    expect(find.text('발행할까요?'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(gateway.statusChanges, isEmpty);

    await choosePublish();
    await tester.tap(
      find.byKey(const ValueKey<String>('admin-confirm-status')),
    );
    await tester.pumpAndSettle();
    expect(gateway.statusChanges, <(String, AdminArticleStatus)>[
      (_articleWithPhotos.id, AdminArticleStatus.published),
    ]);
  });

  testWidgets('a new post starts with the 술결 Instagram link', (tester) async {
    final gateway = await _pumpDashboard(tester, AdminRole.admin);

    await tester.tap(find.byKey(const ValueKey<String>('admin-new-article')));
    await tester.pumpAndSettle();

    final field = tester.widget<TextFormField>(
      find.byKey(const ValueKey<String>('admin-instagram-url')),
    );
    expect(field.controller!.text, AdminArticleEditor.defaultInstagramUrl);
    // The default alone is not a change worth warning about.
    expect(find.byKey(const ValueKey<String>('admin-dirty')), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('admin-save-article')));
    await tester.pumpAndSettle();
    expect(
      gateway.savedDrafts.single.instagramUrl,
      AdminArticleEditor.defaultInstagramUrl,
    );

    // A saved post without a link keeps its empty field.
    await _openEditor(tester, _article.id);
    final existing = tester.widget<TextFormField>(
      find.byKey(const ValueKey<String>('admin-instagram-url')),
    );
    expect(existing.controller!.text, '');
  });

  testWidgets('photos picked for a new post save it once and all upload', (
    tester,
  ) async {
    final picked = <AdminDroppedFile>[
      const AdminDroppedFile(name: 'one.png', bytes: <int>[1]),
      const AdminDroppedFile(name: 'two.jpg', bytes: <int>[2]),
      const AdminDroppedFile(name: 'three.webp', bytes: <int>[3]),
    ];
    final gateway = await _pumpDashboard(
      tester,
      AdminRole.admin,
      pickPhotos: () async => picked,
    );

    await tester.tap(find.byKey(const ValueKey<String>('admin-new-article')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('admin-upload-content')),
    );
    await tester.pumpAndSettle();

    // One quiet save gives the post its id; every photo then goes up.
    expect(gateway.savedDrafts, hasLength(1));
    expect(gateway.savedDrafts.single.id, isNull);
    expect(gateway.uploads.map((u) => u.fileName), <String>[
      'one.png',
      'two.jpg',
      'three.webp',
    ]);
    expect(gateway.uploads.map((u) => u.articleId).toSet(), <String>{
      _article.id,
    });
    expect(find.text('사진 3장을 올렸어요.'), findsOneWidget);
  });

  testWidgets('a new post keeps its id when the reload after saving fails', (
    tester,
  ) async {
    final gateway = await _pumpDashboard(
      tester,
      AdminRole.admin,
      pickPhotos: () async => <AdminDroppedFile>[
        const AdminDroppedFile(name: 'one.png', bytes: <int>[1]),
      ],
    );
    gateway.failLoad = true;

    await tester.tap(find.byKey(const ValueKey<String>('admin-new-article')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('admin-upload-content')),
    );
    await tester.pumpAndSettle();
    // The reload failed, so the editor still shows the post as new.
    expect(find.text('새로고침하지 못했습니다.'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey<String>('admin-upload-content')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-body')),
      '첫 글',
    );
    await tester.tap(find.byKey(const ValueKey<String>('admin-save-article')));
    await tester.pumpAndSettle();

    // One insert, then the same post: no second draft.
    expect(gateway.savedDrafts.map((draft) => draft.id), <String?>[
      null,
      _article.id,
    ]);
    expect(gateway.uploads.map((upload) => upload.articleId), <String>[
      _article.id,
      _article.id,
    ]);
  });

  testWidgets('the body may be left empty', (tester) async {
    final gateway = await _pumpDashboard(tester, AdminRole.admin);
    await _openEditor(tester, _article.id);

    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-body')),
      '',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('admin-dirty')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('admin-save-article')));
    await tester.pumpAndSettle();

    expect(gateway.savedDrafts.single.body, '');
  });

  testWidgets('the preview beside the form follows what is typed', (
    tester,
  ) async {
    await _pumpDashboard(tester, AdminRole.admin);
    await _openEditor(tester, _article.id);

    expect(
      find.byKey(const ValueKey<String>('admin-preview-mode')),
      findsOneWidget,
    );
    expect(find.text(_article.body), findsNWidgets(2));

    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-body')),
      '바뀐 본문이에요.',
    );
    await tester.pumpAndSettle();

    // Once in the field, once in the preview.
    expect(find.text('바뀐 본문이에요.'), findsNWidgets(2));
  });

  testWidgets('leaving with unsaved changes asks first', (tester) async {
    await _pumpDashboard(tester, AdminRole.admin);
    await _openEditor(tester, _article.id);

    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-body')),
      '다른 본문',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('admin-editor-back')));
    await tester.pumpAndSettle();

    expect(find.text('저장하지 않은 변경이 있어요'), findsOneWidget);
    await tester.tap(find.text('계속 편집'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('admin-save-article')),
      findsOneWidget,
    );
  });

  testWidgets('the sidebar and signing out ask before dropping edits', (
    tester,
  ) async {
    final gateway = await _pumpDashboard(tester, AdminRole.admin);
    final sitePosts = find.byKey(
      const ValueKey<String>('admin-nav-site-posts'),
    );

    // Nothing changed: the sidebar just goes.
    await _openEditor(tester, _article.id);
    await tester.tap(sitePosts);
    await tester.pumpAndSettle();
    expect(find.text('저장하지 않은 변경이 있어요'), findsNothing);
    expect(find.text('서비스 점검 안내'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('admin-nav-articles')));
    await tester.pumpAndSettle();
    await _openEditor(tester, _article.id);
    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-body')),
      '다른 본문',
    );
    await tester.pumpAndSettle();

    await tester.tap(sitePosts);
    await tester.pumpAndSettle();
    expect(find.text('저장하지 않은 변경이 있어요'), findsOneWidget);
    await tester.tap(find.text('계속 편집'));
    await tester.pumpAndSettle();
    expect(find.text('다른 본문'), findsWidgets);

    await tester.tap(find.text('로그아웃'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('계속 편집'));
    await tester.pumpAndSettle();
    expect(gateway.signOuts, 0);

    await tester.tap(find.text('로그아웃'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('admin-discard-edits')));
    await tester.pumpAndSettle();
    expect(gateway.signOuts, 1);

    await tester.tap(sitePosts);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('admin-discard-edits')));
    await tester.pumpAndSettle();
    expect(find.text('서비스 점검 안내'), findsOneWidget);
    expect(gateway.savedDrafts, isEmpty);
  });

  testWidgets('the last photo of a published post cannot be deleted', (
    tester,
  ) async {
    final onePhoto = AdminEditorialArticle(
      id: '72000000-0000-4000-8000-000000000006',
      body: '사진이 한 장인 글',
      status: AdminArticleStatus.published,
      publishedAt: DateTime(2026, 9, 1),
      mediaAssets: <EditorialMediaAsset>[_photo('only', 0)],
      interestKeys: const <String>{},
      updatedAt: DateTime(2026, 9, 1),
    );
    final gateway = await _pumpDashboard(
      tester,
      AdminRole.admin,
      articles: <AdminEditorialArticle>[onePhoto],
    );
    await _openEditor(tester, onePhoto.id);

    final delete = find.byKey(
      const ValueKey<String>('admin-media-delete-only'),
    );
    await tester.ensureVisible(delete);
    await tester.tap(delete);
    await tester.pumpAndSettle();

    expect(find.text('사진을 삭제할까요?'), findsNothing);
    expect(
      find.text('발행한 글의 마지막 사진은 지울 수 없어요. 다른 사진을 먼저 올리거나 글을 철회해 주세요.'),
      findsOneWidget,
    );
    expect(gateway.deletedMedia, isEmpty);
  });

  testWidgets('moving a photo stores the photos in the new order', (
    tester,
  ) async {
    final gateway = await _pumpDashboard(
      tester,
      AdminRole.admin,
      articles: <AdminEditorialArticle>[_articleWithPhotos],
    );
    await _openEditor(tester, _articleWithPhotos.id);

    // The first photo is the cover, so nothing is to its left.
    expect(find.text('표지'), findsOneWidget);
    final coverLeft = tester.widget<IconButton>(
      find.byKey(const ValueKey<String>('admin-media-left-cover')),
    );
    expect(coverLeft.onPressed, isNull);

    await tester.tap(
      find.byKey(const ValueKey<String>('admin-media-left-second')),
    );
    await tester.pumpAndSettle();

    expect(gateway.reorders, hasLength(1));
    expect(gateway.reorders.single.articleId, _articleWithPhotos.id);
    expect(gateway.reorders.single.mediaIds, <String>[
      'cover',
      'second',
      'first',
    ]);
  });

  testWidgets('each photo keeps a screen-reader description through a save', (
    tester,
  ) async {
    final described = AdminEditorialArticle(
      id: _articleWithPhotos.id,
      body: _articleWithPhotos.body,
      status: AdminArticleStatus.draft,
      mediaAssets: <EditorialMediaAsset>[
        _photo('cover', 0, altText: '잔에 따라 달라지는 위스키의 향'),
        _photo('first', 1),
        _photo('second', 2, altText: '지울 설명'),
      ],
      interestKeys: const <String>{},
      updatedAt: DateTime(2026, 8, 18),
    );
    final gateway = await _pumpDashboard(
      tester,
      AdminRole.admin,
      articles: <AdminEditorialArticle>[described],
    );
    await _openEditor(tester, described.id);

    Finder field(String id) =>
        find.byKey(ValueKey<String>('admin-media-alt-$id'));
    // Loaded: the stored descriptions fill their photos' fields.
    expect(find.text('사진 설명 (화면 읽기용)'), findsOneWidget);
    expect(find.text('표지 사진 설명 (화면 읽기용)'), findsOneWidget);
    expect(find.text('2번째 사진 설명 (화면 읽기용)'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(field('cover')).controller!.text,
      '잔에 따라 달라지는 위스키의 향',
    );
    expect(tester.widget<TextFormField>(field('first')).controller!.text, '');
    expect(find.byKey(const ValueKey<String>('admin-dirty')), findsNothing);

    await tester.ensureVisible(field('first'));
    await tester.enterText(field('first'), '  잔 모양 세 가지  ');
    await tester.ensureVisible(field('second'));
    await tester.enterText(field('second'), ' ');
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('admin-dirty')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('admin-save-article')));
    await tester.pumpAndSettle();

    // Saved: only the changed photos, trimmed; a blank field clears one.
    expect(gateway.describedMedia, hasLength(1));
    expect(gateway.describedMedia.single.articleId, described.id);
    expect(gateway.describedMedia.single.altTexts, <String, String?>{
      'first': '잔 모양 세 가지',
      'second': null,
    });
  });

  testWidgets('a post saved without touching descriptions stores none', (
    tester,
  ) async {
    final gateway = await _pumpDashboard(
      tester,
      AdminRole.admin,
      articles: <AdminEditorialArticle>[_articleWithPhotos],
    );
    await _openEditor(tester, _articleWithPhotos.id);
    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-body')),
      '고친 글',
    );
    await tester.tap(find.byKey(const ValueKey<String>('admin-save-article')));
    await tester.pumpAndSettle();

    expect(gateway.savedDrafts, hasLength(1));
    expect(gateway.describedMedia, isEmpty);
  });

  testWidgets('an admin writes and publishes a notice, and orders FAQ', (
    tester,
  ) async {
    final gateway = await _pumpDashboard(tester, AdminRole.admin);
    await tester.tap(
      find.byKey(const ValueKey<String>('admin-nav-site-posts')),
    );
    await tester.pumpAndSettle();
    expect(find.text('서비스 점검 안내'), findsOneWidget);
    expect(find.text('탈퇴했는데 다시 쓰고 싶어요.'), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('admin-site-post-new')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-site-post-title')),
      ' 새 기능 안내 ',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-site-post-body')),
      '첫 줄\n둘째 줄',
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('admin-site-post-publish')),
    );
    await tester.pumpAndSettle();
    final notice = gateway.savedSitePosts.single;
    expect(notice.id, isNull);
    expect(notice.kind, AdminSitePostKind.notice);
    expect(notice.title, '새 기능 안내');
    expect(notice.body, '첫 줄\n둘째 줄');
    expect(notice.status, AdminArticleStatus.published);

    await tester.tap(find.text('FAQ'));
    await tester.pumpAndSettle();
    expect(find.text('탈퇴했는데 다시 쓰고 싶어요.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('admin-site-post-new')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-site-post-title')),
      '새 질문',
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('admin-site-post-save-draft')),
    );
    await tester.pumpAndSettle();
    final faq = gateway.savedSitePosts.last;
    expect(faq.kind, AdminSitePostKind.faq);
    expect(faq.sortOrder, 5, reason: 'a new answer goes after the last one');
    expect(faq.status, AdminArticleStatus.draft);

    await tester.tap(find.text('탈퇴했는데 다시 쓰고 싶어요.'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('admin-site-post-delete')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('admin-site-post-delete-confirm')),
    );
    await tester.pumpAndSettle();
    expect(gateway.deletedSitePosts, <String>[_faq.id]);
  });

  testWidgets('an editor drafts notices and only reads published ones', (
    tester,
  ) async {
    final gateway = await _pumpDashboard(tester, AdminRole.editor);
    await tester.tap(
      find.byKey(const ValueKey<String>('admin-nav-site-posts')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('admin-site-post-new')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('admin-site-post-publish')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('admin-site-post-save-draft')),
      findsOneWidget,
    );
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('서비스 점검 안내'));
    await tester.pumpAndSettle();
    expect(find.text('발행했거나 내린 글은 ADMIN만 고칠 수 있습니다.'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('admin-site-post-save-draft')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('admin-site-post-delete')),
      findsNothing,
    );
    expect(gateway.savedSitePosts, isEmpty);
  });

  testWidgets('an admin reads an inquiry and marks it answered', (
    tester,
  ) async {
    final gateway = await _pumpDashboard(tester, AdminRole.admin);
    await tester.tap(find.byKey(const ValueKey<String>('admin-nav-inbox')));
    await tester.pumpAndSettle();
    expect(find.text('답변을 기다리는 문의 1건'), findsOneWidget);
    expect(find.text('오류 신고 · 2026.11.09 · 사진 1장'), findsOneWidget);

    await tester.tap(find.text('기록 저장이 안 돼요'));
    await tester.pumpAndSettle();
    expect(find.text('member@example.test'), findsOneWidget);
    expect(gateway.signedPhotos, <String>[_inquiry.id]);
    await tester.tap(
      find.byKey(const ValueKey<String>('admin-inquiry-answered')),
    );
    await tester.pumpAndSettle();
    expect(gateway.answeredMarks, <(String, bool)>[(_inquiry.id, true)]);
  });

  testWidgets('an editor has no support inbox', (tester) async {
    await _pumpDashboard(tester, AdminRole.editor);
    expect(find.byKey(const ValueKey<String>('admin-nav-inbox')), findsNothing);
  });

  testWidgets('an admin sends a marketing notification once it is confirmed', (
    tester,
  ) async {
    final gateway = await _pumpDashboard(tester, AdminRole.admin);
    await tester.tap(find.byKey(const ValueKey<String>('admin-nav-push')));
    await tester.pumpAndSettle();
    expect(find.text('지금 보내면 회원 2명, 휴대폰 3대가 받아요.'), findsOneWidget);
    expect(find.text('2026.11.10 12:30 · 휴대폰 3대 중 2대'), findsOneWidget);
    expect(find.text('2026.11.09 12:30 · 끝나지 않음'), findsOneWidget);

    FilledButton sendButton() => tester.widget<FilledButton>(
      find.byKey(const ValueKey<String>('admin-push-send')),
    );
    expect(sendButton().onPressed, isNull);
    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-push-title')),
      ' 주말 한 잔 ',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-push-body')),
      '새 글이 올라왔어요',
    );
    await tester.pump();
    // The preview shows the words as the member will get them.
    Finder inPreview(String text) => find.descendant(
      of: find.byKey(const ValueKey<String>('admin-push-preview')),
      matching: find.text(text),
    );
    expect(inPreview('주말 한 잔'), findsOneWidget);
    expect(inPreview('새 글이 올라왔어요'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('admin-push-send')));
    await tester.pumpAndSettle();
    expect(find.text('휴대폰 3대에 보낼까요?'), findsOneWidget);
    expect(gateway.sentPushes, isEmpty);
    await tester.tap(find.byKey(const ValueKey<String>('admin-push-confirm')));
    await tester.pumpAndSettle();

    expect(gateway.sentPushes.single.title, '주말 한 잔');
    expect(gateway.sentPushes.single.body, '새 글이 올라왔어요');
    expect(find.text('휴대폰 3대 중 2대에 보냈습니다.'), findsOneWidget);
    expect(inPreview('제목'), findsOneWidget);
    expect(sendButton().onPressed, isNull);
  });

  testWidgets('a refused send says why, and a failed one keeps its id', (
    tester,
  ) async {
    final gateway = await _pumpDashboard(tester, AdminRole.admin);
    await tester.tap(find.byKey(const ValueKey<String>('admin-nav-push')));
    await tester.pumpAndSettle();

    Future<void> send() async {
      await tester.tap(find.byKey(const ValueKey<String>('admin-push-send')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('admin-push-confirm')),
      );
      await tester.pumpAndSettle();
    }

    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-push-title')),
      '제목',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('admin-push-body')),
      '내용',
    );
    await tester.pump();

    gateway.pushFailure = const AdminMarketingPushException(
      AdminMarketingPushRefusal.nightHours,
    );
    await send();
    expect(find.text('밤 9시부터 아침 8시까지는 보낼 수 없습니다.'), findsOneWidget);

    gateway.pushFailure = const AdminMarketingPushException();
    await send();
    expect(find.text('보내지 못했습니다. 보낸 기록을 확인한 뒤 다시 시도해 주세요.'), findsOneWidget);

    // The words stay, and the next try is the same send to the server.
    gateway.pushFailure = null;
    await send();
    expect(gateway.sentPushes.map((push) => push.id).toSet(), hasLength(1));
    expect(gateway.sentPushes, hasLength(3));
  });

  testWidgets('an editor sends no notifications', (tester) async {
    await _pumpDashboard(tester, AdminRole.editor);
    expect(find.byKey(const ValueKey<String>('admin-nav-push')), findsNothing);
  });

  testWidgets('an admin reads the data the server counted, for a period', (
    tester,
  ) async {
    final gateway = await _pumpDashboard(tester, AdminRole.admin);
    await tester.tap(find.byKey(const ValueKey<String>('admin-nav-insights')));
    await tester.pumpAndSettle();

    expect(gateway.insightDays, <int?>[30]);
    // The first screen opens: a tile with how it compares, and the time
    // its numbers cover.
    expect(find.text('고른 기간에 일어난 일'), findsOneWidget);
    expect(find.text('새 회원'), findsOneWidget);
    expect(find.text('그 전 30일에는 2'), findsOneWidget);
    expect(find.text('최근 30일'), findsWidgets);
    expect(find.text('가입한 회원 중 해 본 사람'), findsNothing);

    // Another screen: a share as a bar, a table's numbers, an empty table.
    await tester.tap(
      find.byKey(const ValueKey<String>('admin-insights-tab-funnel')),
    );
    await tester.pumpAndSettle();
    expect(find.text('고른 기간에 일어난 일'), findsNothing);
    expect(find.text('첫 판정'), findsOneWidget);
    expect(find.text('42%'), findsOneWidget);
    expect(find.text('12명 중 5명'), findsOneWidget);
    expect(find.text('4.5'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
    expect(find.text('아직 없어요.'), findsOneWidget);

    // GA's screen is the last tab, for the same period.
    await tester.tap(
      find.byKey(const ValueKey<String>('admin-insights-tab-ga')),
    );
    await tester.pumpAndSettle();
    expect(find.text('GA 기준'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('183/245'), findsOneWidget);

    await tester.tap(find.text('새로고침'));
    await tester.pumpAndSettle();
    expect(gateway.gaDays, <int?>[30, 30]);
    expect(find.text('183/245'), findsOneWidget);

    // A new period keeps the screen the admin is on.
    await tester.tap(find.text('전체'));
    await tester.pumpAndSettle();
    expect(gateway.insightDays, <int?>[30, 30, null]);
    expect(gateway.gaDays, <int?>[30, 30, null]);
    expect(find.text('183/245'), findsOneWidget);
  });

  testWidgets('when GA cannot be read, the rest of the data still shows', (
    tester,
  ) async {
    final gateway = await _pumpDashboard(tester, AdminRole.admin);
    gateway.gaFails = true;
    await tester.tap(find.byKey(const ValueKey<String>('admin-nav-insights')));
    await tester.pumpAndSettle();

    expect(find.text('고른 기간에 일어난 일'), findsOneWidget);
    await tester.tap(find.text('앱·웹 방문 (GA)'));
    await tester.pumpAndSettle();
    expect(find.text('GA 숫자를 불러오지 못했습니다.'), findsOneWidget);

    gateway.gaFails = false;
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text('GA 기준'), findsOneWidget);
    expect(gateway.gaDays, <int?>[30, 30]);
  });

  testWidgets('an editor reads no data', (tester) async {
    await _pumpDashboard(tester, AdminRole.editor);
    expect(
      find.byKey(const ValueKey<String>('admin-nav-insights')),
      findsNothing,
    );
  });

  testWidgets('an editor only reads a post once it was published', (
    tester,
  ) async {
    await _pumpDashboard(
      tester,
      AdminRole.editor,
      articles: <AdminEditorialArticle>[_article, _published, _withdrawn],
    );

    for (final id in <String>[_published.id, _withdrawn.id]) {
      await _openEditor(tester, id);
      expect(
        find.byKey(const ValueKey<String>('admin-read-only')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey<String>('admin-save-article')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const ValueKey<String>('admin-body')),
                matching: find.byType(TextField),
              ),
            )
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<ButtonStyleButton>(
              find.byKey(const ValueKey<String>('admin-upload-content')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const ValueKey<String>('admin-editor-back')));
      await tester.pumpAndSettle();
    }

    // A draft never published stays the editor's to change.
    await _openEditor(tester, _article.id);
    expect(find.byKey(const ValueKey<String>('admin-read-only')), findsNothing);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey<String>('admin-save-article')),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('editor cannot see publish or permanent delete actions', (
    tester,
  ) async {
    await _pumpDashboard(tester, AdminRole.editor);
    await _openEditor(tester, _article.id);

    expect(
      find.byKey(const ValueKey<String>('admin-publish-article')),
      findsNothing,
    );
    expect(find.byTooltip('초안 삭제'), findsNothing);
  });
}

Finder _row(String id) => find.byKey(ValueKey<String>('admin-article-$id'));

Future<_FakeAdminGateway> _pumpDashboard(
  WidgetTester tester,
  AdminRole role, {
  List<AdminEditorialArticle>? articles,
  AdminPhotoPicker? pickPhotos,
}) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final bootstrap = AdminEditorialBootstrap(
    role: role,
    articles: articles ?? <AdminEditorialArticle>[_article],
  );
  final gateway = _FakeAdminGateway(session: _session, bootstrap: bootstrap);
  await tester.pumpWidget(
    MaterialApp(
      home: AdminDashboardScreen(
        gateway: gateway,
        session: _session,
        initialBootstrap: bootstrap,
        pickPhotos: pickPhotos,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return gateway;
}

Future<void> _openEditor(WidgetTester tester, String id) async {
  await tester.tap(_row(id));
  await tester.pumpAndSettle();
}

const _session = AdminAuthSession(
  userId: '10000000-0000-4000-8000-000000000001',
  email: 'admin@example.com',
);

final _article = AdminEditorialArticle(
  id: '72000000-0000-4000-8000-000000000001',
  body: '산미는 이런 느낌이에요.\n\n레몬처럼 상큼한 감각이에요.',
  status: AdminArticleStatus.draft,
  mediaAssets: const <EditorialMediaAsset>[],
  interestKeys: const <String>{'wine'},
  updatedAt: DateTime(2026, 8, 18),
);

final _published = AdminEditorialArticle(
  id: '72000000-0000-4000-8000-000000000003',
  body: '',
  status: AdminArticleStatus.published,
  publishedAt: DateTime(2026, 9, 1),
  mediaAssets: const <EditorialMediaAsset>[],
  interestKeys: const <String>{},
  updatedAt: DateTime(2026, 9, 1),
);

EditorialMediaAsset _photo(String id, int order, {String? altText}) =>
    EditorialMediaAsset(id: id, sortOrder: order, altText: altText);

final _articleWithPhotos = AdminEditorialArticle(
  id: '72000000-0000-4000-8000-000000000002',
  body: '사진이 있는 글',
  status: AdminArticleStatus.draft,
  mediaAssets: <EditorialMediaAsset>[
    _photo('cover', 0),
    _photo('first', 1),
    _photo('second', 2),
  ],
  interestKeys: const <String>{},
  updatedAt: DateTime(2026, 8, 18),
);

final _otherWithPhotos = AdminEditorialArticle(
  id: '72000000-0000-4000-8000-000000000004',
  body: '사진이 있는 다른 글',
  status: AdminArticleStatus.draft,
  mediaAssets: <EditorialMediaAsset>[_photo('other', 0)],
  interestKeys: const <String>{},
  updatedAt: DateTime(2026, 8, 17),
);

final _withdrawn = AdminEditorialArticle(
  id: '72000000-0000-4000-8000-000000000005',
  body: '내린 글',
  status: AdminArticleStatus.withdrawn,
  publishedAt: DateTime(2026, 9, 2),
  mediaAssets: const <EditorialMediaAsset>[],
  interestKeys: const <String>{},
  updatedAt: DateTime(2026, 9, 3),
);

class _FakeAdminGateway implements AdminEditorialGateway {
  _FakeAdminGateway({
    required this.session,
    required this.bootstrap,
    this.signInFailure,
  });

  final AdminAuthSession? session;
  final AdminEditorialException? signInFailure;
  final AdminEditorialBootstrap? bootstrap;
  final List<(String, String)> signIns = <(String, String)>[];
  final List<AdminArticleDraft> savedDrafts = <AdminArticleDraft>[];
  final List<(String, AdminArticleStatus)> statusChanges =
      <(String, AdminArticleStatus)>[];
  final List<({String articleId, List<String> mediaIds})> reorders =
      <({String articleId, List<String> mediaIds})>[];
  final List<AdminMediaUpload> uploads = <AdminMediaUpload>[];
  List<AdminSitePost> sitePosts = <AdminSitePost>[_notice, _faq];
  final List<AdminSitePostDraft> savedSitePosts = <AdminSitePostDraft>[];
  final List<String> deletedSitePosts = <String>[];
  final StreamController<AdminAuthSession?> _sessions =
      StreamController<AdminAuthSession?>.broadcast();

  @override
  AdminAuthSession? get currentSession => session;

  @override
  Stream<AdminAuthSession?> get sessionChanges => _sessions.stream;

  @override
  Future<void> signIn({
    required String loginId,
    required String password,
  }) async {
    if (signInFailure case final failure?) throw failure;
    signIns.add((loginId, password));
  }

  int signOuts = 0;

  /// Makes every reload of the dashboard fail.
  bool failLoad = false;

  @override
  Future<void> signOut() async => signOuts += 1;

  @override
  Future<AdminEditorialBootstrap?> loadBootstrap() async {
    if (failLoad) {
      throw const AdminEditorialException(AdminEditorialOperation.load);
    }
    return bootstrap;
  }

  @override
  Future<List<AdminEditorialArticle>> fetchArticles() async =>
      bootstrap?.articles ?? const <AdminEditorialArticle>[];

  @override
  Future<String> saveArticle(AdminArticleDraft draft) async {
    savedDrafts.add(draft);
    return draft.id ?? _article.id;
  }

  @override
  Future<void> changeStatus(String articleId, AdminArticleStatus status) async {
    statusChanges.add((articleId, status));
  }

  @override
  Future<void> deleteDraft(String articleId) async {}

  @override
  Future<void> uploadMedia(AdminMediaUpload upload) async {
    uploads.add(upload);
  }

  final List<String> deletedMedia = <String>[];

  @override
  Future<void> deleteMedia(EditorialMediaAsset media) async =>
      deletedMedia.add(media.id);

  @override
  Future<void> reorderMedia(String articleId, List<String> mediaIds) async {
    reorders.add((articleId: articleId, mediaIds: mediaIds));
  }

  final List<({String articleId, Map<String, String?> altTexts})>
  describedMedia = <({String articleId, Map<String, String?> altTexts})>[];

  @override
  Future<void> describeMedia(
    String articleId,
    Map<String, String?> altTexts,
  ) async {
    describedMedia.add((articleId: articleId, altTexts: altTexts));
  }

  @override
  Future<List<AdminSitePost>> fetchSitePosts() async => sitePosts;

  @override
  Future<String> saveSitePost(AdminSitePostDraft draft) async {
    savedSitePosts.add(draft);
    return draft.id ?? 'new-site-post';
  }

  @override
  Future<void> deleteSitePost(String id) async {
    deletedSitePosts.add(id);
  }

  List<AdminSupportInquiry> inquiries = <AdminSupportInquiry>[_inquiry];
  final List<(String, bool)> answeredMarks = <(String, bool)>[];
  final List<String> signedPhotos = <String>[];

  @override
  Future<List<AdminSupportInquiry>> fetchSupportInquiries() async => inquiries;

  @override
  Future<void> setSupportInquiryAnswered(
    String id, {
    required bool answered,
  }) async {
    answeredMarks.add((id, answered));
  }

  @override
  Future<List<String>> inquiryPhotoUrls(String inquiryId) async {
    signedPhotos.add(inquiryId);
    return const <String>[];
  }

  final List<int?> insightDays = <int?>[];

  @override
  Future<AdminInsights> loadInsights({required int? days}) async {
    insightDays.add(days);
    AdminInsightCell cell(num? value, [int? of]) =>
        AdminInsightCell(value: value, of: of);
    return AdminInsights(
      days: days,
      generatedAt: DateTime(2026, 12, 18, 9, 30),
      sections: <AdminInsightSection>[
        AdminInsightSection(
          key: 'overview',
          title: '요약',
          note: '고른 기간에 회원이 얼마나 늘었고 무엇을 했는지예요.',
          tables: <AdminInsightTable>[
            AdminInsightTable(
              key: 'totals',
              title: '고른 기간에 일어난 일',
              note: null,
              columns: const <String>['수'],
              rows: <AdminInsightRow>[
                AdminInsightRow(
                  label: '새 회원',
                  cells: <AdminInsightCell>[cell(3)],
                  note: '그 전 30일에는 2',
                ),
              ],
              form: AdminInsightForm.tiles,
              period: '최근 30일',
            ),
          ],
        ),
        AdminInsightSection(
          key: 'funnel',
          title: '가입과 재방문',
          note: null,
          tables: <AdminInsightTable>[
            AdminInsightTable(
              key: 'steps',
              title: '가입한 회원 중 해 본 사람',
              note: '가입한 회원이 어디까지 갔는지예요.',
              columns: const <String>['회원'],
              rows: <AdminInsightRow>[
                AdminInsightRow(
                  label: '첫 판정',
                  cells: <AdminInsightCell>[cell(5, 12)],
                ),
              ],
              form: AdminInsightForm.bars,
              period: '최근 30일',
              unit: '명',
            ),
            AdminInsightTable(
              key: 'badges',
              title: '판정마다 나중에 준 별점',
              note: null,
              columns: const <String>['평균 별점', '4주 뒤'],
              rows: <AdminInsightRow>[
                AdminInsightRow(
                  label: '딱 맞는 PICK',
                  cells: <AdminInsightCell>[cell(4.5), cell(null, 12)],
                ),
              ],
            ),
            const AdminInsightTable(
              key: 'empty',
              title: '결과가 없던 검색어',
              note: null,
              columns: <String>['사람'],
              rows: <AdminInsightRow>[],
            ),
          ],
        ),
      ],
    );
  }

  final List<int?> gaDays = <int?>[];
  bool gaFails = false;

  @override
  Future<AdminInsightSection> loadGaInsights({required int? days}) async {
    gaDays.add(days);
    if (gaFails) {
      throw const AdminEditorialException(AdminEditorialOperation.load);
    }
    return const AdminInsightSection(
      key: 'ga',
      title: 'GA 기준',
      note: null,
      tables: <AdminInsightTable>[
        AdminInsightTable(
          key: 'platforms',
          title: '플랫폼별 사용자',
          note: null,
          columns: <String>['사용자'],
          rows: <AdminInsightRow>[
            AdminInsightRow(
              label: '웹',
              cells: <AdminInsightCell>[AdminInsightCell(value: 183, of: 245)],
            ),
          ],
        ),
      ],
    );
  }

  final List<({String id, String title, String body})> sentPushes =
      <({String id, String title, String body})>[];
  AdminMarketingPushException? pushFailure;

  @override
  Future<AdminMarketingPushOverview> loadMarketingPushOverview() async =>
      AdminMarketingPushOverview(
        memberCount: 2,
        deviceCount: 3,
        pushes: <AdminMarketingPush>[
          AdminMarketingPush(
            id: 'push-2',
            title: '지난 알림',
            body: '지난 내용',
            startedAt: DateTime(2026, 11, 10, 12, 30),
            finishedAt: DateTime(2026, 11, 10, 12, 31),
            deviceCount: 3,
            sentCount: 2,
          ),
          AdminMarketingPush(
            id: 'push-1',
            title: '끊긴 알림',
            body: '끊긴 내용',
            startedAt: DateTime(2026, 11, 9, 12, 30),
            finishedAt: null,
            deviceCount: null,
            sentCount: null,
          ),
        ],
      );

  @override
  Future<AdminMarketingPushResult> sendMarketingPush({
    required String id,
    required String title,
    required String body,
  }) async {
    sentPushes.add((id: id, title: title, body: body));
    if (pushFailure case final failure?) throw failure;
    return const AdminMarketingPushResult(deviceCount: 3, sentCount: 2);
  }
}

final _inquiry = AdminSupportInquiry(
  id: 'inquiry-1',
  type: AdminSupportInquiryType.bug,
  replyEmail: 'member@example.test',
  content: '기록 저장이 안 돼요',
  photoCount: 1,
  createdAt: DateTime.utc(2026, 11, 9),
  answeredAt: null,
);

final _notice = AdminSitePost(
  id: 'notice-1',
  kind: AdminSitePostKind.notice,
  title: '서비스 점검 안내',
  body: '11월 10일 새벽에 점검해요.',
  sortOrder: 0,
  status: AdminArticleStatus.published,
  publishedAt: DateTime.utc(2026, 11, 9),
  updatedAt: DateTime.utc(2026, 11, 9),
);

final _faq = AdminSitePost(
  id: 'faq-1',
  kind: AdminSitePostKind.faq,
  title: '탈퇴했는데 다시 쓰고 싶어요.',
  body: '탈퇴 후 30일 안에 다시 로그인하면 그대로 복구돼요.',
  sortOrder: 4,
  status: AdminArticleStatus.published,
  publishedAt: null,
  updatedAt: DateTime.utc(2026, 11, 9),
);
