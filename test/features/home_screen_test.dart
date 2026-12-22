import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/design/app_tokens.dart';
import 'package:soolgyul/src/widgets/app_button.dart';
import 'package:soolgyul/src/widgets/app_chip.dart';
import 'package:soolgyul/src/widgets/app_glass.dart';
import 'package:soolgyul/src/widgets/app_icon.dart';
import 'package:soolgyul/src/widgets/app_icon_button.dart';
import 'package:soolgyul/src/widgets/app_surface.dart';
import 'package:soolgyul/src/widgets/main_tab_title.dart';
import 'package:soolgyul/src/features/preferences/presentation/history/preference_history_screen.dart';
import 'package:soolgyul/src/features/preferences/data/preference_history_content.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/features/home/presentation/home_screens.dart';
import 'package:soolgyul/src/features/taste_card/presentation/taste_card_screen.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_gateway.dart';
import 'package:soolgyul/src/features/taste_card/data/taste_card_result.dart';
import 'package:soolgyul/src/navigation/app_route.dart';

import '../support/app_test_harness.dart';
import '../support/provider_harness.dart';
import '../support/design_taste_card.dart';
import '../support/card_menu.dart';

Future<void> pumpPage(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(411, 891);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: page),
    ),
  );
  // A page still loading shows a spinner, which never settles.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<({List<String> taps})> pumpHome(
  WidgetTester tester, {
  bool findInPhoto = false,
  bool scanCamera = false,
  String? tasteNickname,
  bool openTasteCard = false,
}) async {
  final taps = <String>[];
  await pumpPage(
    tester,
    withProviders(
      child: HomeScreen(
        onOpenTasteFit: () => taps.add('fit'),
        onStartRecord: () => taps.add('record'),
        onScanCamera: scanCamera ? () => taps.add('camera') : null,
        onFindInPhoto: findInPhoto ? () => taps.add('photo') : null,
        tasteNickname: tasteNickname,
        onOpenTasteCard: openTasteCard ? () => taps.add('tasteCard') : null,
      ),
    ),
  );
  return (taps: taps);
}

void main() {
  group('HomeScreen', () {
    testWidgets('shows the fit search bar and the 결이 card banner, and no old '
        'photo tiles or lines', (tester) async {
      await pumpHome(tester);

      expect(find.text(HomeScreen.heroHeadline), findsOneWidget);
      expect(find.text(HomeScreen.findCopy), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('home-search-bar')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('home-gyeol-banner')),
        findsOneWidget,
      );
      expect(find.text('나의 취향 조각'), findsNothing);
      expect(find.text(HomeScreen.scanCameraLabel), findsNothing);
      expect(find.text(HomeScreen.findInPhotoLabel), findsNothing);
      // One part on the page, no box, no line.
      expect(find.byType(AppSection), findsOneWidget);
      expect(find.byType(AppSectionRule), findsNothing);
      expect(find.text('다음 한 잔 가이드'), findsNothing);
    });

    testWidgets('the 술결 logo stands at the top left, in line with the boxes, '
        'in place of a written title', (tester) async {
      await pumpHome(tester);

      final logo = find.byKey(const ValueKey<String>('home-logo'));
      final firstBox = find.byType(AppSection).first;
      expect(logo, findsOneWidget);
      expect(tester.getTopLeft(logo).dx, tester.getTopLeft(firstBox).dx);
      expect(
        tester.getBottomLeft(logo).dy,
        lessThan(tester.getTopLeft(firstBox).dy),
      );
      expect(find.text('홈'), findsNothing);
      expect(find.byType(MainTabTitle), findsNothing);
    });

    testWidgets('기록하기 is a chip at the right end of the logo\'s line and '
        'starts a record; the logo and the boxes stand where they did', (
      tester,
    ) async {
      final result = await pumpHome(tester);
      final logo = find.byKey(const ValueKey<String>('home-logo'));
      final chip = find.byKey(const ValueKey<String>('home-record-chip'));
      final firstBox = find.byType(AppSection).first;

      // The page's top room, the logo, the same room again and a little
      // more down to the first part.
      expect(tester.getTopLeft(logo).dy, AppSpacing.lg);
      expect(tester.getSize(logo).height, 24);
      expect(
        tester.getTopLeft(firstBox).dy,
        AppSpacing.lg + 24 + AppSpacing.lg + AppSpacing.sm,
      );

      expect(
        find.descendant(of: chip, matching: find.text('기록하기')),
        findsOneWidget,
      );
      expect(tester.widget<AppChip>(chip).leadingIcon, AppIconAsset.edit);
      expect(tester.widget<AppChip>(chip).tone, AppChipTone.brand);
      expect(tester.getCenter(chip).dy, tester.getCenter(logo).dy);
      expect(tester.getRect(chip).right, tester.getRect(firstBox).right);
      expect(tester.getSize(chip).height, AppSizes.minimumTapTarget);
      expect(tester.getRect(chip).top, greaterThanOrEqualTo(0));
      expect(
        tester.getRect(chip).bottom,
        lessThanOrEqualTo(tester.getTopLeft(firstBox).dy),
      );

      await tester.tap(chip);
      expect(result.taps, <String>['record']);
    });

    testWidgets('a narrow phone with large text keeps the logo and 기록하기 on '
        'one line', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpHome(tester);
      tester.view.physicalSize = const Size(360, 780);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.takeException(), isNull);
      final logo = find.byKey(const ValueKey<String>('home-logo'));
      final chip = find.byKey(const ValueKey<String>('home-record-chip'));
      expect(tester.getRect(logo).right, lessThan(tester.getRect(chip).left));
      expect(tester.getCenter(chip).dy, tester.getCenter(logo).dy);
    });

    testWidgets('the fit search bar under the header reads 이 술, 나한테 맞을까? '
        'and opens the taste-fit search', (tester) async {
      final result = await pumpHome(tester);
      final logo = find.byKey(const ValueKey<String>('home-logo'));
      final record = find.byKey(const ValueKey<String>('home-record-chip'));
      final search = find.byKey(const ValueKey<String>('home-search-bar'));

      expect(
        find.byKey(const ValueKey<String>('home-search-chip')),
        findsNothing,
      );
      expect(find.text('술 검색'), findsNothing);
      expect(find.text(HomeScreen.findCopy), findsOneWidget);
      expect(tester.getRect(search).left, tester.getRect(logo).left);
      expect(tester.getRect(search).right, tester.getRect(record).right);
      expect(
        tester.getTopLeft(search).dy,
        greaterThan(tester.getBottomLeft(record).dy),
      );
      final headline = find.text(HomeScreen.heroHeadline);
      expect(headline, findsOneWidget);
      expect(
        tester.getBottomLeft(headline).dy,
        lessThanOrEqualTo(tester.getTopLeft(search).dy),
      );
      expect(
        tester
            .widget<Material>(
              find
                  .descendant(of: search, matching: find.byType(Material))
                  .first,
            )
            .color,
        AppColors.warmSandSoft,
      );
      await tester.tap(search);
      await tester.pumpAndSettle();
      expect(result.taps, <String>['fit']);
    });

    testWidgets('the camera at the search bar\'s right end is hidden without '
        'a photo way in', (tester) async {
      await pumpHome(tester);

      expect(
        find.byKey(const ValueKey<String>('home-camera-button')),
        findsNothing,
      );
    });

    testWidgets('the camera opens a glass popover under the button with '
        '카메라로 찍기 and 앨범에서 찾기, each opening its own way in', (tester) async {
      final result = await pumpHome(
        tester,
        scanCamera: true,
        findInPhoto: true,
      );
      final search = find.byKey(const ValueKey<String>('home-search-bar'));
      final camera = find.byKey(const ValueKey<String>('home-camera-button'));

      expect(camera, findsOneWidget);
      final cameraButton = tester.widget<AppIconButton>(camera);
      expect(cameraButton.variant, AppIconButtonVariant.filled);
      expect(cameraButton.tone, AppIconButtonTone.onAccent);
      expect(
        tester.getRect(camera).left,
        greaterThan(tester.getCenter(search).dx),
      );
      expect(
        tester.getRect(camera).right,
        lessThanOrEqualTo(tester.getRect(search).right),
      );

      await tester.tap(camera);
      await tester.pumpAndSettle();

      // The camera opens its menu under the button, not the fit search and
      // not a bottom sheet.
      expect(result.taps, isEmpty);
      final menu = find.byKey(const ValueKey<String>('home-camera-sheet'));
      expect(menu, findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(AppGlass), findsOneWidget);
      final menuRect = tester.getRect(menu);
      expect(menuRect.top, greaterThan(tester.getRect(camera).bottom));
      expect(menuRect.right, closeTo(tester.getRect(camera).right, 1));
      expect(menuRect.width, AppFindMenu.width);
      expect(find.text(HomeScreen.scanCameraLabel), findsOneWidget);
      expect(find.text(HomeScreen.scanCameraNote), findsOneWidget);
      expect(find.text(HomeScreen.findInPhotoLabel), findsOneWidget);
      expect(find.text(HomeScreen.findInPhotoNote), findsOneWidget);
      expect(find.byType(Divider), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('home-scan-camera')));
      await tester.pumpAndSettle();
      expect(result.taps, <String>['camera']);
      expect(menu, findsNothing);

      await tester.tap(camera);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('home-find-in-photo')),
      );
      await tester.pumpAndSettle();
      expect(result.taps, <String>['camera', 'photo']);
      expect(menu, findsNothing);
    });

    testWidgets('a tap outside the photo menu closes it with no choice', (
      tester,
    ) async {
      final result = await pumpHome(
        tester,
        scanCamera: true,
        findInPhoto: true,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('home-camera-button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('home-camera-sheet')),
        findsOneWidget,
      );

      await tester.tapAt(const Offset(20, 700));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('home-camera-sheet')),
        findsNothing,
      );
      expect(result.taps, isEmpty);
    });

    testWidgets('with only one photo way in, the menu offers only that one', (
      tester,
    ) async {
      final result = await pumpHome(tester, scanCamera: true);

      await tester.tap(
        find.byKey(const ValueKey<String>('home-camera-button')),
      );
      await tester.pumpAndSettle();

      expect(find.text(HomeScreen.scanCameraLabel), findsOneWidget);
      expect(find.text(HomeScreen.findInPhotoLabel), findsNothing);
      expect(find.byType(Divider), findsNothing);

      await tester.tap(find.byKey(const ValueKey<String>('home-scan-camera')));
      await tester.pumpAndSettle();
      expect(result.taps, <String>['camera']);
    });

    testWidgets('the 결이 banner shows the nickname, invites in plain words, '
        'and opens the card', (tester) async {
      final result = await pumpHome(tester, openTasteCard: true);
      final banner = find.byKey(const ValueKey<String>('home-gyeol-banner'));

      expect(banner, findsOneWidget);
      // A crisp white card with a hairline edge, apart from the warm sand
      // search pill above it.
      final bannerMaterial = tester.widget<Material>(
        find.descendant(of: banner, matching: find.byType(Material)).first,
      );
      expect(bannerMaterial.color, AppColors.surfaceCard);
      final bannerShape = bannerMaterial.shape! as RoundedRectangleBorder;
      expect(bannerShape.side.color, AppColors.borderSubtle);
      expect(bannerShape.side.width, 1);
      expect(find.text(HomeScreen.tasteCardInviteEyebrow), findsOneWidget);
      expect(find.text(HomeScreen.tasteCardFallback), findsOneWidget);
      expect(find.text(HomeScreen.tasteCardEyebrow), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('home-gyeol-mascot')),
        findsOneWidget,
      );

      await tester.tap(banner);
      expect(result.taps, <String>['tasteCard']);

      await pumpHome(tester, tasteNickname: '베이커리 러버');
      expect(find.text('베이커리 러버'), findsOneWidget);
      expect(find.text(HomeScreen.tasteCardEyebrow), findsOneWidget);
      expect(find.text(HomeScreen.tasteCardInviteEyebrow), findsNothing);
      expect(find.text(HomeScreen.tasteCardFallback), findsNothing);
    });
  });

  group('a saved card in the app', () {
    const resultId = '20000000-0000-4000-8000-000000000009';
    Future<_History> openHistoryRecord(
      WidgetTester tester,
      _Cards cards,
    ) async {
      final history = _History(resultId);
      await pumpAppAtRoute(
        tester,
        AppRoute.preference,
        defaultAppTestViewport,
        null,
        null,
        cards,
        null,
        null,
        null,
        history,
      );
      final record = find.byKey(ValueKey<String>('history-record-$resultId'));
      await tester.ensureVisible(record);
      await tester.pumpAndSettle();
      await tester.tap(record);
      await tester.pumpAndSettle();
      return history;
    }

    Future<void> answerDelete(WidgetTester tester, {required bool yes}) async {
      await chooseCardAction(tester, '삭제');
      expect(find.text('술결 기록을 삭제할까요?'), findsOneWidget);
      await tester.tap(
        find.byKey(
          ValueKey<String>(
            yes ? 'record-delete-confirm' : 'record-delete-cancel',
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a saved card is deleted only after the reader says yes', (
      tester,
    ) async {
      final cards = _Cards();
      final history = await openHistoryRecord(tester, cards);

      await answerDelete(tester, yes: false);
      expect(cards.deleted, isEmpty);
      expect(find.byType(TasteCardScreen), findsOneWidget);

      await answerDelete(tester, yes: true);
      expect(cards.deleted, [resultId]);
      expect(find.byType(TasteCardScreen), findsNothing);
      expect(find.text('기록을 삭제했어요.'), findsOneWidget);
      expect(history.loads, 2, reason: 'the list reloads without the record');
    });

    testWidgets('삭제 shows it is working and takes one tap only', (
      tester,
    ) async {
      final cards = _Cards()..deleteGate = Completer<void>();
      await openHistoryRecord(tester, cards);
      await chooseCardAction(tester, '삭제');
      const confirm = ValueKey<String>('record-delete-confirm');

      await tester.tap(find.byKey(confirm));
      await tester.pump();

      // The sheet stays up with the button busy while the server works.
      expect(find.text('술결 기록을 삭제할까요?'), findsOneWidget);
      expect(tester.widget<AppButton>(find.byKey(confirm)).isLoading, isTrue);
      await tester.tap(find.byKey(confirm), warnIfMissed: false);
      await tester.pump();
      expect(cards.deleted, [resultId]);

      cards.deleteGate!.complete();
      await tester.pumpAndSettle();
      expect(cards.deleted, [resultId]);
      expect(find.text('술결 기록을 삭제할까요?'), findsNothing);
      expect(find.byType(TasteCardScreen), findsNothing);
      expect(find.byType(PreferenceHistoryScreen), findsOneWidget);
      expect(find.text('기록을 삭제했어요.'), findsOneWidget);
    });

    testWidgets(
      'a 취향 record opens its card, and deleting it reloads the list',
      (tester) async {
        final cards = _Cards();
        final history = _History(resultId);
        await pumpAppAtRoute(
          tester,
          AppRoute.preference,
          defaultAppTestViewport,
          null,
          null,
          cards,
          null,
          null,
          null,
          history,
        );
        final record = find.byKey(ValueKey<String>('history-record-$resultId'));
        await tester.ensureVisible(record);
        await tester.pumpAndSettle();
        await tester.tap(record);
        await tester.pumpAndSettle();
        expect(cards.fetched, [resultId]);
        expect(find.byType(TasteCardScreen), findsOneWidget);

        await answerDelete(tester, yes: true);
        expect(cards.deleted, [resultId]);
        expect(find.byType(TasteCardScreen), findsNothing);
        expect(find.byType(PreferenceHistoryScreen), findsOneWidget);
        expect(history.loads, 2, reason: 'the list reloads without the record');
        expect(
          find.byKey(ValueKey<String>('history-record-$resultId')),
          findsNothing,
        );
      },
    );

    testWidgets('a reopened card closes back where it came from', (
      tester,
    ) async {
      await openHistoryRecord(tester, _Cards());
      expect(find.byType(TasteCardScreen), findsOneWidget);
      expect(find.text('홈으로'), findsNothing);

      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(find.byType(TasteCardScreen), findsNothing);
      expect(find.byType(PreferenceHistoryScreen), findsOneWidget);
    });

    testWidgets('a card that fails to open says so, not that making failed', (
      tester,
    ) async {
      await openHistoryRecord(tester, _Cards(fail: true));
      expect(find.text('술결 카드를 불러오지 못했어요'), findsOneWidget);
      expect(find.text('술결 카드를 완성하지 못했어요'), findsNothing);
      expect(find.byTooltip('이전 화면으로 이동'), findsOneWidget);
    });

    testWidgets('a refused delete keeps the card on screen', (tester) async {
      final cards = _Cards(failDelete: true);
      await openHistoryRecord(tester, cards);

      await answerDelete(tester, yes: true);
      expect(cards.deleted, [resultId]);
      expect(find.byType(TasteCardScreen), findsOneWidget);
      expect(find.text('기록을 삭제하지 못했어요. 다시 시도해 주세요.'), findsOneWidget);
    });

    testWidgets('a history record opens the saved card it came from', (
      tester,
    ) async {
      final cards = _Cards();
      await openHistoryRecord(tester, cards);

      expect(cards.fetched, [resultId]);
      final screen = tester.widget<TasteCardScreen>(
        find.byType(TasteCardScreen),
      );
      expect(screen.viewData.snapshotRef, designTasteCard.snapshotRef);
    });

    testWidgets('a card that fails to load shows the retry state', (
      tester,
    ) async {
      final cards = _Cards(fail: true);
      await openHistoryRecord(tester, cards);

      expect(find.text('술결 카드를 불러오지 못했어요'), findsOneWidget);
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expect(cards.fetched, [resultId, resultId]);
    });
  });
}

class _Cards implements TasteCardGateway {
  _Cards({this.fail = false, this.failDelete = false});
  final bool fail;
  final bool failDelete;
  final fetched = <String>[];
  final deleted = <String>[];

  /// When set, a delete does not finish until this does.
  Completer<void>? deleteGate;

  @override
  Future<void> deleteOwnedResult(String resultId) async {
    deleted.add(resultId);
    await deleteGate?.future;
    if (failDelete) {
      throw const TasteCardGatewayException(TasteCardGatewayOperation.delete);
    }
  }

  @override
  bool get isAuthenticated => true;

  @override
  Future<TasteCardCreateOutcome> create(CreateTasteCardResultRequest r) =>
      throw UnimplementedError();

  @override
  Future<TasteCardResult> convert(AnonymousTasteCardConversionRequest r) =>
      throw UnimplementedError();

  @override
  Future<TasteCardResult> fetchOwnedResult(String resultId) async {
    fetched.add(resultId);
    if (fail) {
      throw const TasteCardGatewayException(TasteCardGatewayOperation.detail);
    }
    final viewData = designTasteCard;
    return TasteCardResult(
      resultId: resultId,
      recordId: '30000000-0000-4000-8000-000000000009',
      snapshotRef: viewData.snapshotRef,
      ownership: TasteCardOwnership.saved,
      viewData: viewData,
    );
  }
}

/// One record this month until it is deleted.
class _History implements PreferenceHistoryGateway {
  _History(this.resultId);
  final String resultId;
  int loads = 0;

  @override
  Future<DateTime?> latestRecordedAt() async => null;

  @override
  Future<List<HistoryRecord>> loadAll() async => const <HistoryRecord>[];

  @override
  Future<List<HistoryRecord>> loadMonth(DateTime month) async {
    loads++;
    if (loads > 1) return const <HistoryRecord>[];
    final now = DateTime.now();
    return [
      HistoryRecord(
        resultId: resultId,
        title: '샤토 테스트',
        categoryKey: 'wine',
        categoryLabel: '와인',
        recordedAt: DateTime(now.year, now.month, now.day, 12),
      ),
    ];
  }
}
