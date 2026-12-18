import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/widgets/word_wrapped_text.dart';
import 'package:soolgyul/src/app/flows/app_gateways.dart';
import 'package:soolgyul/src/app/flows/flow_host.dart';
import 'package:soolgyul/src/app/flows/share_coordinator.dart';
import 'package:soolgyul/src/features/friends/data/friends_words.dart';
import 'package:soolgyul/src/features/friends/data/share_gateway.dart';
import 'package:soolgyul/src/features/friends/presentation/share_card/share_card_view.dart';
import 'package:soolgyul/src/features/friends/presentation/share_card/share_composer.dart';
import 'package:soolgyul/src/features/friends/presentation/share_card/story_image.dart';
import 'package:soolgyul/src/navigation/app_router.dart';
import 'package:soolgyul/src/widgets/app_button.dart';
import 'package:soolgyul/src/widgets/app_glass.dart';

import '../support/app_test_harness.dart';
import '../support/fake_share.dart';

Finder _key(String key) => find.byKey(ValueKey<String>(key));

const _longQuote =
    '처음엔 연기가 확 올라와서 놀랐는데 마실수록 달큰한 맛이 뒤따라와서 어느새 한 잔을 다 비웠어요. '
    '다음에 친구들이 오면 꼭 같이 마시고 싶은 술이에요. 가격도 이 정도면 충분히 만족스러워요.';

Future<void> _pumpCard(
  WidgetTester tester,
  ShareCard card, {
  ImageProvider? photo,
  double width = 300,
}) => pumpTestScreen(
  tester,
  Center(
    child: SizedBox(
      width: width,
      child: ShareCardView(card, photo: photo),
    ),
  ),
);

/// A one-pixel picture to stand for a bottle's photo.
final ImageProvider _photo = MemoryImage(
  Uint8List.fromList(const <int>[
    0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, //
    0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1f, 0x15, 0xc4, 0x89, 0x00, 0x00, 0x00,
    0x0d, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9c, 0x63, 0xf8, 0xcf, 0xc0, 0xf0,
    0x1f, 0x00, 0x05, 0x00, 0x01, 0xff, 0x89, 0x99, 0x3d, 0x1d, 0x00, 0x00,
    0x00, 0x00, 0x49, 0x45, 0x4e, 0x44, 0xae, 0x42, 0x60, 0x82,
  ]),
);

class _Host implements FlowHost {
  _Host(this.context);

  @override
  final BuildContext context;
  final feedback = <String>[];

  @override
  bool get mounted => true;

  @override
  AppRouter get router => throw UnimplementedError();

  @override
  void refresh(VoidCallback update) => update();

  @override
  void showFeedback(String message, {bool success = false}) =>
      feedback.add(message);

  @override
  void back() {}
}

/// A tap on the card's own margin, outside the text area: it cycles the colour.
Future<void> _tapCardEdge(WidgetTester tester) => tester.tapAt(
  tester.getTopLeft(_key('share-card-tap')) + const Offset(6, 6),
);

void main() {
  group('ShareCardView', () {
    testWidgets('draws the name, kind line, place, words, details and '
        'wordmark on the server tone, in white', (tester) async {
      await _pumpCard(tester, testShareCard('r1'), photo: _photo);
      expect(tester.takeException(), isNull);
      final card = tester.widget<Container>(_key('share-card'));
      expect(
        (card.decoration! as BoxDecoration).color,
        const Color(0xFF7A4B3A),
      );
      expect((card.decoration! as BoxDecoration).boxShadow, isNotEmpty);
      expect(find.text('라프로익 10년'), findsOneWidget);
      expect(find.text('싱글 몰트 위스키 · 40%'), findsOneWidget);
      expect(find.text('영국 아일라'), findsOneWidget);
      expect(find.text('스모키 · 바닷바람 · 바닐라'), findsOneWidget);
      expect(find.text('5~10만원'), findsOneWidget);
      expect(
        tester.widget<WordWrappedText>(_key('share-card-quote')).text,
        '연기가 부드러웠어요',
      );
      expect(find.text('버번 캐스크'), findsOneWidget);
      expect(_key('share-card-photo'), findsOneWidget);
      expect(
        tester.widget<WordWrappedText>(_key('share-card-quote')).style.color,
        Colors.white,
      );
      // 3:4: a little taller than wide.
      expect(
        tester.getSize(_key('share-card')).height,
        moreOrLessEquals(tester.getSize(_key('share-card')).width * 4 / 3),
      );
    });

    testWidgets('draws each row as a dim label and its value, and the levels '
        'as five dots each', (tester) async {
      await _pumpCard(tester, testShareCard('r1'));
      expect(tester.takeException(), isNull);
      for (final label in <String>['향', '맛', '가격대', '숙성']) {
        expect(find.text(label), findsOneWidget);
      }
      // The labels stand in one column, the values start at one edge.
      final left = tester.getTopLeft(find.text('향')).dx;
      expect(tester.getTopLeft(find.text('가격대')).dx, left);
      expect(
        tester.getTopLeft(find.text('5~10만원')).dx,
        tester.getTopLeft(find.text('스모키 · 바닷바람 · 바닐라')).dx,
      );
      expect(
        tester.widget<Text>(find.text('향')).style!.color!.a,
        lessThan(tester.widget<Text>(find.text('5~10만원')).style!.color!.a),
      );
      for (final label in <String>['단맛', '바디', '피트']) {
        expect(find.text(label), findsOneWidget);
      }
      int dots(String suffix) => find
          .byWidgetPredicate(
            (widget) =>
                widget.key is ValueKey<String> &&
                (widget.key! as ValueKey<String>).value.startsWith(
                  'share-card-dot-',
                ) &&
                (widget.key! as ValueKey<String>).value.endsWith(suffix),
          )
          .evaluate()
          .length;
      expect(dots('-on'), 2 + 4 + 3);
      expect(dots('-off'), 3 + 1 + 2);
      // One line at the card's width.
      expect(
        tester.getSize(_key('share-card-detail-1')).height,
        tester.getSize(_key('share-card-detail-0')).height,
      );
    });

    testWidgets('a long message ends with … where it cannot be touched, '
        'at no less than the smallest size', (tester) async {
      await _pumpCard(tester, testShareCard('r1', quote: _longQuote * 4));
      final quote = tester.widget<WordWrappedText>(_key('share-card-quote'));
      expect(quote.cutMark, isNull);
      expect(quote.onCutTap, isNull);
      expect(
        quote.style.fontSize,
        ShareCardView.quoteMinSize * 300 / ShareCardView.designWidth,
      );
      final shown = tester.widget<Text>(
        find.descendant(
          of: _key('share-card-quote'),
          matching: find.byType(Text),
        ),
      );
      expect(shown.overflow, TextOverflow.ellipsis);
      expect(shown.data!.contains('더보기'), isFalse);
    });

    testWidgets('a short quote is set bigger than a long one', (tester) async {
      await _pumpCard(tester, testShareCard('r1', quote: '또 마실래요'));
      final short = tester
          .widget<WordWrappedText>(_key('share-card-quote'))
          .style
          .fontSize!;
      await _pumpCard(tester, testShareCard('r1', quote: _longQuote));
      final long = tester
          .widget<WordWrappedText>(_key('share-card-quote'))
          .style
          .fontSize!;
      expect(short, greaterThan(long));
    });

    testWidgets('a story picture of a very long message is still drawn', (
      tester,
    ) async {
      final png = await tester.runAsync(
        () => buildStoryImage(
          testShareCard('r1', quote: _longQuote * 4),
          photo: _photo,
        ),
      );
      expect(png, isNotEmpty);
    });

    testWidgets('a very long quote and a long name overflow nothing', (
      tester,
    ) async {
      final card = testShareCard(
        'r1',
        quote: _longQuote * 4,
        name: '샤토 마르고 그랑 크뤼 클라세 오 메독 2015 리저브 스페셜 에디션 매그넘',
        details: const <ShareCardRow>[
          ShareCardRow(
            label: '향',
            text: '아주 긴 한 줄 아주 긴 한 줄 아주 긴 한 줄 아주 긴 한 줄 아주 긴 한 줄',
          ),
          ShareCardRow(
            label: '맛',
            levels: <ShareCardLevel>[
              ShareCardLevel(label: '단맛', level: 5),
              ShareCardLevel(label: '바디', level: 1),
              ShareCardLevel(label: '피트', level: 3),
            ],
          ),
          ShareCardRow(label: '가격대', text: '50만원 이상'),
          ShareCardRow(label: '숙성', text: '아주 긴 셰리 캐스크 이름 · 아주 긴 버번 캐스크 이름'),
        ],
      );
      for (final width in <double>[240, 300, 340]) {
        await _pumpCard(tester, card, photo: _photo, width: width);
        expect(tester.takeException(), isNull, reason: 'width $width');
        expect(
          tester.widget<WordWrappedText>(_key('share-card-quote')).maxLines,
          greaterThan(1),
        );
      }
    });

    testWidgets('without a photo the name starts at the left; without '
        'details, place or words those are left out', (tester) async {
      await _pumpCard(
        tester,
        testShareCard(
          'r1',
          details: const <ShareCardRow>[],
          place: null,
          quote: null,
        ),
      );
      expect(tester.takeException(), isNull);
      expect(_key('share-card-photo'), findsNothing);
      expect(_key('share-card-detail-0'), findsNothing);
      expect(_key('share-card-place'), findsNothing);
      expect(_key('share-card-quote'), findsNothing);
      final card = tester.getTopLeft(_key('share-card'));
      expect(
        tester.getTopLeft(find.text('라프로익 10년')).dx - card.dx,
        26 * 300 / 320,
      );
    });

    testWidgets('an unreadable tone falls back to the app colour', (
      tester,
    ) async {
      expect(ShareCardView.toneOf('nope'), isNot(const Color(0xFF7A4B3A)));
      expect(ShareCardView.toneOf('#112233'), const Color(0xFF112233));
    });
  });

  group('the story picture', () {
    testWidgets('is a 1080 by 1920 PNG', (tester) async {
      final png = await tester.runAsync(
        () => buildStoryImage(testShareCard('r1'), photo: _photo),
      );
      final codec = await tester.runAsync(() => ui.instantiateImageCodec(png!));
      final frame = await tester.runAsync(() => codec!.getNextFrame());
      expect((frame!.image.width, frame.image.height), (1080, 1920));
    });
  });

  group('the composer page', () {
    Future<List<ShareCard>> open(
      WidgetTester tester, {
      required Future<ShareCard> card,
      bool sends = true,
      VoidCallback? onUnavailable,
    }) async {
      final sent = <ShareCard>[];
      await pumpTestScreen(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => openShareComposer(
              context,
              card: card,
              onUnavailable: onUnavailable,
              onSend: (card) async {
                sent.add(card);
                return sends;
              },
            ),
            child: const Text('열기'),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      return sent;
    }

    testWidgets('is a page: the title, a back button, the card, the colour '
        'dots, the field and the send button under them', (tester) async {
      await open(tester, card: Future.value(testShareCard('r1')));
      expect(find.text(ShareWords.composerTitle), findsOneWidget);
      expect(find.byTooltip('이전 화면으로 이동'), findsOneWidget);
      expect(_key('share-tone-dots'), findsOneWidget);
      expect(_key('share-card'), findsOneWidget);
      final buttons = find.byType(AppButton);
      expect(buttons, findsNWidgets(1));
      expect(_key('share-message'), findsOneWidget);
      expect(
        tester.widget<AppButton>(_key('share-send')).variant,
        AppButtonVariant.primary,
      );
      expect(find.text(ShareWords.kakao), findsOneWidget);
      // The field lies inside the card, not under it.
      expect(
        find.descendant(
          of: _key('share-card'),
          matching: _key('share-message'),
        ),
        findsOneWidget,
      );
      // The words sit straight on the card's colour: no box, no outline.
      final look = tester
          .widget<InputDecorator>(
            find.descendant(
              of: _key('share-message'),
              matching: find.byType(InputDecorator),
            ),
          )
          .decoration;
      expect(look.filled, isFalse);
      expect(look.enabledBorder, InputBorder.none);
      expect(look.focusedBorder, InputBorder.none);
      expect(_key('share-close'), findsNothing);
      expect(
        find.descendant(of: buttons, matching: find.byType(AppGlass)),
        findsNothing,
      );
      // The page is a route, not a sheet.
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        tester.getBottomLeft(_key('share-send')).dy,
        greaterThan(tester.getBottomLeft(_key('share-card')).dy),
      );
    });

    testWidgets('the words are typed in the card itself: the cursor is there '
        'on opening, the hint is faint in it', (tester) async {
      await open(tester, card: Future.value(testShareCard('r1', quote: null)));
      final field = find.descendant(
        of: _key('share-card'),
        matching: find.byKey(const ValueKey<String>('share-message')),
      );
      expect(field, findsOneWidget);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue,
      );
      expect(
        tester.widget<TextField>(field).decoration!.hintText,
        ShareWords.messageHint,
      );
      expect(_key('share-counter'), findsNothing);
      await tester.enterText(field, '이거 꼭 마셔 봐');
      await tester.pump();
      expect(find.text('이거 꼭 마셔 봐'), findsOneWidget);
      expect(_key('share-counter'), findsNothing);
      // The field wears the quote's colour.
      expect(tester.widget<TextField>(field).style!.color, Colors.white);
    });

    testWidgets('the text shrinks with its length, to the minimum', (
      tester,
    ) async {
      await open(tester, card: Future.value(testShareCard('r1', quote: null)));
      final field = _key('share-message');
      double size() => tester.widget<TextField>(field).style!.fontSize!;
      await tester.enterText(field, '짧게');
      await tester.pump();
      final short = size();
      await tester.enterText(field, '가' * ShareWords.messageMax);
      await tester.pump();
      expect(size(), lessThan(short));
    });

    testWidgets('the words stop at 300 characters, saying so once per '
        'attempt, with no counter', (tester) async {
      expect(ShareWords.messageMax, 300);
      await open(tester, card: Future.value(testShareCard('r1')));
      final field = tester.widget<TextField>(_key('share-message'));
      expect(_key('share-counter'), findsNothing);
      await tester.enterText(_key('share-message'), '가' * 300);
      await tester.pump();
      expect(find.text('300자까지 쓸 수 있어요'), findsNothing);
      // Pasting past the end keeps what fits and tells once.
      await tester.enterText(_key('share-message'), '가' * 350);
      await tester.pump();
      expect(field.controller!.text.runes.length, 300);
      expect(find.text('300자까지 쓸 수 있어요'), findsOneWidget);
      // One more letter: told again, for that attempt.
      await tester.enterText(_key('share-message'), '${'가' * 300}나');
      await tester.pump();
      expect(field.controller!.text.runes.length, 300);
      expect(find.text('300자까지 쓸 수 있어요'), findsOneWidget);
    });

    testWidgets('touching the card goes round its tones, the dots follow', (
      tester,
    ) async {
      await open(tester, card: Future.value(testShareCard('r1')));
      Color cardColour() =>
          ((tester.widget<Container>(_key('share-card'))).decoration!
                  as BoxDecoration)
              .color!;
      Finder dot(String tone) => _key('share-tone-dot-$tone');
      double dotSize(String tone) => tester.getSize(dot(tone)).width;
      expect(find.byKey(const ValueKey<String>('share-tone-dots')), findsOne);
      expect(cardColour(), const Color(0xFF7A4B3A));
      expect(dotSize('#7A4B3A'), greaterThan(dotSize('#6B1D2E')));
      await _tapCardEdge(tester);
      await tester.pump();
      expect(cardColour(), const Color(0xFF6B1D2E));
      expect(dotSize('#6B1D2E'), greaterThan(dotSize('#7A4B3A')));
      await _tapCardEdge(tester);
      await _tapCardEdge(tester);
      await tester.pump();
      expect(cardColour(), const Color(0xFF7A4B3A));
    });

    testWidgets('the card sent has the typed words and the picked tone', (
      tester,
    ) async {
      final sent = await open(
        tester,
        card: Future.value(testShareCard('r1', quote: '서버가 쓴 말')),
      );
      await tester.enterText(_key('share-message'), '  주말에 같이  ');
      await _tapCardEdge(tester);
      await tester.pump();
      await tester.tap(_key('share-send'));
      await tester.pumpAndSettle();
      expect(sent.single.quote, '주말에 같이');
      expect(sent.single.tone, '#6B1D2E');
      expect(sent.single.recordId, 'r1');
    });

    testWidgets('the server draft fills the words; kept, it is what is sent', (
      tester,
    ) async {
      final sent = await open(
        tester,
        card: Future.value(
          testShareCard('r1', quote: null, draft: '묻고 싱글몰트로 가.'),
        ),
      );
      final field = tester.widget<TextField>(_key('share-message'));
      expect(field.controller!.text, '묻고 싱글몰트로 가.');
      expect(_key('share-card-hint'), findsNothing);
      await tester.tap(_key('share-send'));
      await tester.pumpAndSettle();
      expect(sent.single.quote, '묻고 싱글몰트로 가.');
      expect(sent.single.draft, isNull);
    });

    testWidgets('a cleared draft sends no quote', (tester) async {
      final sent = await open(
        tester,
        card: Future.value(testShareCard('r1', quote: null, draft: '묻고 가.')),
      );
      await tester.enterText(_key('share-message'), '');
      await tester.tap(_key('share-send'));
      await tester.pumpAndSettle();
      expect(sent.single.quote, isNull);
    });

    testWidgets('without words the card is sent without a quote', (
      tester,
    ) async {
      final sent = await open(tester, card: Future.value(testShareCard('r1')));
      await tester.tap(_key('share-send'));
      await tester.pumpAndSettle();
      expect(sent.single.quote, isNull);
      expect(sent.single.tone, '#7A4B3A');
    });

    testWidgets('fits a phone with the keyboard open and scrolls', (
      tester,
    ) async {
      await open(tester, card: Future.value(testShareCard('r1')));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(_key('share-send'));
      await tester.pumpAndSettle();
      expect(_key('share-send'), findsOneWidget);
    });

    testWidgets('the button is part of the scrolling page, right under the '
        'dots, not pinned', (tester) async {
      await open(tester, card: Future.value(testShareCard('r1')));
      expect(
        find.ancestor(
          of: _key('share-send'),
          matching: find.byType(SingleChildScrollView),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(_key('share-send')).dy -
            tester.getBottomLeft(_key('share-tone-dots')).dy,
        lessThan(60),
      );
      // With the keyboard up the page scrolls the button into reach.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      final screen =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(_key('share-send')).dy,
        lessThan(screen - 300),
      );
    });

    testWidgets('shows a quiet frame while the card is read', (tester) async {
      final reading = Completer<ShareCard>();
      await open(tester, card: reading.future);
      expect(_key('share-card-loading'), findsOneWidget);
      expect(_key('share-card'), findsNothing);
      reading.complete(testShareCard('r1'));
      await tester.pumpAndSettle();
      expect(_key('share-card'), findsOneWidget);
    });

    testWidgets('a card that cannot be read closes the page', (tester) async {
      var told = 0;
      final reading = Completer<ShareCard>();
      await open(tester, card: reading.future, onUnavailable: () => told++);
      expect(find.text(ShareWords.composerTitle), findsOneWidget);
      reading.completeError(StateError('down'));
      await tester.pumpAndSettle();
      expect(find.text(ShareWords.composerTitle), findsNothing);
      expect(told, 1);
    });

    testWidgets('카카오톡으로 공유 sends the card and pops the page; back only '
        'closes', (tester) async {
      final sent = await open(tester, card: Future.value(testShareCard('r1')));
      await tester.tap(find.byTooltip('이전 화면으로 이동'));
      await tester.pumpAndSettle();
      expect(sent, isEmpty);
      expect(find.text(ShareWords.composerTitle), findsNothing);
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      await tester.tap(_key('share-send'));
      await tester.pumpAndSettle();
      expect(sent.single.recordId, 'r1');
      expect(find.text(ShareWords.composerTitle), findsNothing);
    });

    testWidgets('a send that fails keeps the page and says so', (tester) async {
      await open(tester, card: Future.value(testShareCard('r1')), sends: false);
      await tester.tap(_key('share-send'));
      await tester.pumpAndSettle();
      expect(find.text(ShareWords.composerTitle), findsOneWidget);
      expect(find.text(ShareWords.sendFailed), findsOneWidget);
    });
  });

  group('the popup after a record is saved', () {
    late FakeShare share;
    late FakeShareCardSender sender;
    late ShareCoordinator coordinator;

    Future<void> pumpCoordinator(WidgetTester tester) async {
      share = FakeShare();
      sender = FakeShareCardSender();
      await pumpTestScreen(tester, const SizedBox.shrink());
      final context = tester.element(find.byType(SizedBox).first);
      coordinator = ShareCoordinator(
        _Host(context),
        AppGateways(
          sensoryQuestionnaireLoader: loadTestSensoryQuestionnaire,
          share: share,
          shareCardSender: sender,
        ),
        overPages: () => context,
        openRecord: (_) async {},
        openRecords: () {},
      );
    }

    testWidgets('asks for 4 stars; 공유 pushes the composer page, which sends '
        'the card with its link and pops', (tester) async {
      await pumpCoordinator(tester);
      share.cards['r1'] = testShareCard('r1', rating: 4);
      unawaited(coordinator.offerAfterSave('r1'));
      await tester.pumpAndSettle();
      expect(find.text('혼자만 알기엔 좀 아까운데...'), findsOneWidget);
      expect(find.text(ShareWords.composerTitle), findsNothing);
      expect(coordinator.offered, contains('r1'));
      await tester.tap(_key('share-offer-share'));
      await tester.pumpAndSettle();
      expect(find.text(ShareWords.offerQuestion), findsNothing);
      expect(find.text(ShareWords.composerTitle), findsOneWidget);
      await tester.tap(_key('share-send'));
      await tester.pumpAndSettle();
      expect(sender.sent.single.card.recordId, 'r1');
      expect(
        sender.sent.single.link,
        'https://soolgyul.test/share/#s=token-r1',
      );
      expect(find.text(ShareWords.composerTitle), findsNothing);
    });

    testWidgets('the link is made with the words and the tone picked', (
      tester,
    ) async {
      await pumpCoordinator(tester);
      share.cards['r1'] = testShareCard('r1', rating: 4);
      unawaited(coordinator.offerAfterSave('r1'));
      await tester.pumpAndSettle();
      await tester.tap(_key('share-offer-share'));
      await tester.pumpAndSettle();
      await tester.enterText(_key('share-message'), '한잔 하자');
      await _tapCardEdge(tester);
      await tester.pump();
      await tester.tap(_key('share-send'));
      await tester.pumpAndSettle();
      expect(share.links.single.id, 'r1');
      expect(share.links.single.message, '한잔 하자');
      expect(share.links.single.tone, '#6B1D2E');
      expect(sender.sent.single.card.quote, '한잔 하자');
      expect(sender.sent.single.card.tone, '#6B1D2E');
    });

    testWidgets('a drink not drunk is shared by its drink id', (tester) async {
      await pumpCoordinator(tester);
      share.cards['drink-9'] = testShareCard('9', quote: null, drinkOnly: true);
      unawaited(coordinator.openDrinkShare('drink-9'));
      await tester.pumpAndSettle();
      expect(_key('share-card'), findsOneWidget);
      await tester.enterText(_key('share-message'), '네 입맛일 듯');
      await tester.tap(_key('share-send'));
      await tester.pumpAndSettle();
      expect(share.done, contains('card:drink-9'));
      expect(share.links.single.id, 'drink-9');
      expect(share.links.single.message, '네 입맛일 듯');
      expect(sender.sent.single.card.recordId, isNull);
    });

    testWidgets('asks for 또 마시고 싶어요 whatever the stars', (tester) async {
      await pumpCoordinator(tester);
      share.cards['r1'] = testShareCard('r1', rating: 2, revisit: 'want_again');
      unawaited(coordinator.offerAfterSave('r1'));
      await tester.pumpAndSettle();
      expect(find.text(ShareWords.offerQuestion), findsOneWidget);
    });

    testWidgets('never asks for 3 stars, and 취소 closes the popup and sends '
        'nothing', (tester) async {
      await pumpCoordinator(tester);
      share.cards['r1'] = testShareCard('r1', rating: 3, revisit: 'maybe');
      share.cards['r2'] = testShareCard('r2', rating: null);
      await coordinator.offerAfterSave('r1');
      await coordinator.offerAfterSave('r2');
      await tester.pumpAndSettle();
      expect(find.text(ShareWords.offerQuestion), findsNothing);
      expect(find.text(ShareWords.composerTitle), findsNothing);
      expect(coordinator.offered, isEmpty);
      share.cards['r3'] = testShareCard('r3', rating: 5);
      unawaited(coordinator.offerAfterSave('r3'));
      await tester.pumpAndSettle();
      expect(find.text(ShareWords.offerQuestion), findsOneWidget);
      await tester.tap(_key('share-offer-cancel'));
      await tester.pumpAndSettle();
      expect(find.text(ShareWords.offerQuestion), findsNothing);
      expect(find.text(ShareWords.composerTitle), findsNothing);
      expect(sender.sent, isEmpty);
    });

    testWidgets('a card that cannot be read opens nothing', (tester) async {
      await pumpCoordinator(tester);
      await coordinator.offerAfterSave('missing');
      await tester.pumpAndSettle();
      expect(find.text(ShareWords.offerQuestion), findsNothing);
      expect(find.text(ShareWords.composerTitle), findsNothing);
    });
  });
}
