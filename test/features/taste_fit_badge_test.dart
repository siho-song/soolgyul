import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/taste_fit_badge.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/taste_fit_headline.dart';

void main() {
  test('each verdict has its own face and words; an unjudged bottle none', () {
    final faces = <TasteFitBadge, String?>{
      for (final badge in TasteFitBadge.known)
        badge: TasteFitBadgeIcon.assetOf(badge),
    };
    final labels = <TasteFitBadge, String?>{
      for (final badge in TasteFitBadge.known)
        badge: TasteFitRowBadge.labelOf(badge),
    };
    final pills = <TasteFitBadge, String?>{
      for (final badge in TasteFitBadge.known)
        badge: TasteFitRowBadge.pillLabelOf(badge),
    };
    expect(labels, <TasteFitBadge, String?>{
      TasteFitBadge.star: '딱 맞는 PICK',
      TasteFitBadge.neutral: '무난한 PICK',
      TasteFitBadge.unfamiliar: '낯선 PICK',
      TasteFitBadge.caution: '아쉬운 PICK',
      TasteFitBadge.noInfo: null,
    });
    expect(pills, <TasteFitBadge, String?>{
      TasteFitBadge.star: '딱 맞는',
      TasteFitBadge.neutral: '무난한',
      TasteFitBadge.unfamiliar: '낯선',
      TasteFitBadge.caution: '아쉬운',
      TasteFitBadge.noInfo: null,
    });
    expect(faces[TasteFitBadge.noInfo], isNull);
    final drawn = faces.values.nonNulls.toList();
    expect(drawn.toSet(), hasLength(4));
    for (final asset in drawn) {
      expect(File(asset).existsSync(), isTrue, reason: asset);
    }
  });

  test('each judged verdict owns a pill fill and ink no other has', () {
    final judged = <TasteFitBadge>[
      TasteFitBadge.star,
      TasteFitBadge.neutral,
      TasteFitBadge.unfamiliar,
      TasteFitBadge.caution,
    ];
    final fills = <Object?>{};
    final inks = <Object?>{};
    for (final badge in judged) {
      final (fill, ink) = TasteFitColors.pillOf(badge);
      fills.add(fill);
      inks.add(ink);
    }
    expect(fills, hasLength(4));
    expect(inks, hasLength(4));
  });

  test('each judged verdict has its own 결이 peeking over the pill; an '
      'unjudged bottle none', () {
    final peeks = <TasteFitBadge, String?>{
      for (final badge in TasteFitBadge.known)
        badge: TasteFitHeadline.peekAssetOf(badge),
    };
    expect(peeks[TasteFitBadge.noInfo], isNull);
    final drawn = peeks.values.nonNulls.toList();
    expect(drawn.toSet(), hasLength(4));
    for (final asset in drawn) {
      expect(File(asset).existsSync(), isTrue, reason: asset);
    }
  });

  testWidgets('the detail pill takes the search list fill and ink with 결이 '
      'on top', (tester) async {
    TasteFitVerdict verdictOf(TasteFitBadge badge) => TasteFitVerdict(
      drinkId: 'x',
      badge: badge,
      shown: true,
      rank: 0,
      headline: TasteFitRowBadge.labelOf(badge) ?? '',
      tags: const <String>[],
      sentence: '',
      gauges: const <TasteFitGauge>[],
      facts: const <TasteFitFact>[],
    );
    for (final badge in <TasteFitBadge>[
      TasteFitBadge.star,
      TasteFitBadge.neutral,
      TasteFitBadge.unfamiliar,
      TasteFitBadge.caution,
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(child: TasteFitHeadline(verdict: verdictOf(badge))),
          ),
        ),
      );
      final (fill, ink) = TasteFitColors.pillOf(badge);
      final pill = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey<String>('taste-fit-verdict-pill')),
      );
      expect((pill.decoration as BoxDecoration).color, fill, reason: '$badge');
      final label = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey<String>('taste-fit-verdict-pill')),
          matching: find.byType(Text),
        ),
      );
      expect(label.style!.color, ink, reason: '$badge');
      expect(label.data, TasteFitRowBadge.labelOf(badge));
      final peek = tester.widget<Image>(
        find.descendant(
          of: find.byType(TasteFitHeadline),
          matching: find.byType(Image),
        ),
      );
      expect(
        (peek.image as AssetImage).assetName,
        TasteFitHeadline.peekAssetOf(badge),
      );
    }
    // A bottle the server did not judge wears no pill.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: TasteFitHeadline(verdict: verdictOf(TasteFitBadge.noInfo)),
          ),
        ),
      ),
    );
    expect(
      find.byKey(const ValueKey<String>('taste-fit-verdict-pill')),
      findsNothing,
    );
    expect(find.byType(Image), findsNothing);
  });

  test('the server names survive a round trip', () {
    for (final badge in TasteFitBadge.known) {
      expect(TasteFitBadge.fromWire(badge.wire), badge);
    }
    expect(TasteFitBadge.fromWire('unfamiliar'), TasteFitBadge.unfamiliar);
    expect(TasteFitBadge.fromWire('no_info'), TasteFitBadge.noInfo);
  });
}
