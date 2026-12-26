import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/core/catalog/drink_type.dart';
import 'package:soolgyul/src/design/app_theme.dart';
import 'package:soolgyul/src/features/my_taste/data/my_taste_gateway.dart';
import 'package:soolgyul/src/features/my_taste/data/my_taste_words.dart';
import 'package:soolgyul/src/features/my_taste/presentation/my_taste_screen.dart';
import 'package:soolgyul/src/widgets/app_knob_gauge.dart';
import 'package:soolgyul/src/widgets/app_state_view.dart';

import '../support/my_tastes.dart';

Future<List<String>> pumpTaste(
  WidgetTester tester,
  FakeMyTasteGateway gateway, {
  String nickname = '술결러',
  int revision = 0,
  Size size = const Size(390, 844),
}) async {
  final taps = <String>[];
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: MyTasteScreen(
          gateway: gateway,
          nickname: nickname,
          revision: revision,
          onStartRecord: () => taps.add('record'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return taps;
}

Finder tab(DrinkType kind) =>
    find.byKey(ValueKey<String>('taste-kind:${kind.key}'));
final _openMoments = find.byKey(const ValueKey<String>('taste-moments-open'));

void main() {
  testWidgets('it opens on the newest record\'s 주종 and says the nickname, the '
      'style, the gauges and the aromas', (tester) async {
    await pumpTaste(tester, FakeMyTasteGateway(myTaste()));

    expect(find.text('술결러님의 위스키 취향은'), findsOneWidget);
    expect(find.text('달콤하고 묵직한'), findsOneWidget);
    expect(find.text('셰리파'), findsOneWidget);
    expect(find.text(MyTasteWords.lookalike), findsOneWidget);
    expect(find.text('셰리 캐스크에서 익힌 싱글 몰트'), findsOneWidget);
    expect(find.text('건포도와 꿀처럼 달고, 오래 남아요.'), findsOneWidget);
    expect(find.text('꽤 달콤하고, 오래 남는 맛'), findsOneWidget);
    expect(find.byType(AppRangeBar), findsNWidgets(5));
    expect(find.text(MyTasteWords.liked), findsOneWidget);
    expect(find.text(MyTasteWords.minded), findsOneWidget);
    expect(find.text(MyTasteWords.aromas), findsOneWidget);
    expect(find.text('다크 초콜릿'), findsOneWidget);
    expect(find.text(MyTasteWords.oneRecordHint), findsNothing);
    // The word on the liked side of a gauge is the bold one.
    FontWeight? weightOf(String word) =>
        tester.widget<Text>(find.text(word)).style?.fontWeight;
    expect(weightOf('스위트'), FontWeight.w700);
    expect(weightOf('드라이'), FontWeight.w500);
    expect(weightOf('논피트'), FontWeight.w700);
    expect(
      find.bySemanticsLabel('피트, 논피트부터 강한 피트까지 5단계, 좋아하신 자리 1에서 2, 아쉬워하신 자리 5'),
      findsOneWidget,
    );
  });

  testWidgets('더보기 opens the moments it changed, newest first, and the X '
      'closes them', (tester) async {
    await pumpTaste(tester, FakeMyTasteGateway(myTaste()));
    expect(find.text('전에는 순하고 달콤한 버번파였어요', findRichText: true), findsOneWidget);

    await tester.tap(_openMoments);
    await tester.pumpAndSettle();
    expect(find.text(MyTasteWords.moments), findsOneWidget);
    expect(find.text(MyTasteWords.now), findsOneWidget);
    expect(find.text('2026.12.08'), findsOneWidget);
    expect(find.text('글렌드로낙 12년을 드신 날부터'), findsOneWidget);
    expect(find.text('더 묵직해요'), findsOneWidget);
    expect(find.text('더 달콤해요'), findsOneWidget);
    expect(find.text('시바스 리갈 12년이 첫 위스키 기록이었어요'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('달콤하고 묵직한 셰리파')).dy,
      lessThan(tester.getTopLeft(find.text('순하고 달콤한 버번파')).dy),
    );

    await tester.tap(find.byKey(const ValueKey<String>('taste-moments-close')));
    await tester.pumpAndSettle();
    expect(find.text(MyTasteWords.moments), findsNothing);
  });

  testWidgets('many moments keep to four fifths of the screen and scroll, the '
      'ones before told short', (tester) async {
    await pumpTaste(
      tester,
      FakeMyTasteGateway(
        myTaste(
          moments: <TasteMoment>[
            for (var month = 12; month > 2; month--)
              TasteMoment(
                nickname: '$month월의 셰리파',
                recordedAt: DateTime(2026, month, 3),
                note: '$month월의 술을 드신 날부터',
                changes: <String>['$month월에는 더 달콤해요'],
                photoUrl: null,
              ),
          ],
        ),
      ),
    );
    await tester.tap(_openMoments);
    await tester.pumpAndSettle();

    final heading = tester.getTopLeft(find.text(MyTasteWords.moments)).dy;
    expect(heading, greaterThan(844 * .2));
    expect(find.text('12월에는 더 달콤해요'), findsOneWidget);
    expect(find.text('11월에는 더 달콤해요'), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.text('3월의 셰리파').hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(find.text(MyTasteWords.moments)).dy, heading);
  });

  testWidgets('one record is a first impression: steps in place of ranges, and '
      'no legend', (tester) async {
    await pumpTaste(tester, FakeMyTasteGateway(myTaste()));
    await tester.tap(tab(DrinkType.sake));
    await tester.pumpAndSettle();

    expect(find.text('술결러님의 사케 첫인상은'), findsOneWidget);
    expect(find.text(MyTasteWords.oneRecordHint), findsOneWidget);
    expect(find.text(MyTasteWords.aromasOfOne), findsOneWidget);
    expect(find.text(MyTasteWords.liked), findsNothing);
    expect(_openMoments, findsNothing);
  });

  testWidgets('a 주종 without a record asks for one, and one without a liked '
      'bottle says it is still watching', (tester) async {
    final taps = await pumpTaste(tester, FakeMyTasteGateway(myTaste()));

    await tester.tap(tab(DrinkType.koreanTraditional));
    await tester.pumpAndSettle();
    expect(find.text('전통주 취향은 아직 모르겠어요'), findsOneWidget);
    expect(find.text('기록이 하나만 있어도\n어떤 전통주와 닮으셨는지 알려 드려요.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('my-taste-record')));
    expect(taps, <String>['record']);

    await tester.tap(tab(DrinkType.wine));
    await tester.pumpAndSettle();
    expect(find.text('와인 취향은 조금 더 지켜볼게요'), findsOneWidget);
    expect(find.textContaining('어떤 와인과'), findsOneWidget);
  });

  testWidgets('a failed read offers a retry, and a new record is read behind '
      'the taste on screen', (tester) async {
    final gateway = FakeMyTasteGateway(myTaste())..failing = true;
    await pumpTaste(tester, gateway);
    expect(find.text(MyTasteWords.loadFailed), findsOneWidget);

    gateway.failing = false;
    await tester.tap(find.byType(AppRetryButton));
    await tester.pumpAndSettle();
    expect(find.text('셰리파'), findsOneWidget);

    final slow = gateway.held = Completer<void>();
    gateway.taste = myTaste(name: '아일라파');
    await pumpTaste(tester, gateway, revision: 1);
    expect(find.text('셰리파'), findsOneWidget);
    slow.complete();
    await tester.pumpAndSettle();
    expect(find.text('아일라파'), findsOneWidget);
  });

  testWidgets('a narrow phone and a long nickname overflow nothing', (
    tester,
  ) async {
    await pumpTaste(
      tester,
      FakeMyTasteGateway(myTaste(words: '드라이하고 여운이 긴', name: '게뷔르츠트라미너파')),
      nickname: '열두글자까지되는이름이에요',
      size: const Size(320, 640),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(_openMoments);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
