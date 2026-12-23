import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:soolgyul/src/features/taste_fit/data/taste_fit_verdict.dart';
import 'package:soolgyul/src/features/taste_fit/presentation/widgets/taste_fit_badge.dart';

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

  test('the server names survive a round trip', () {
    for (final badge in TasteFitBadge.known) {
      expect(TasteFitBadge.fromWire(badge.wire), badge);
    }
    expect(TasteFitBadge.fromWire('unfamiliar'), TasteFitBadge.unfamiliar);
    expect(TasteFitBadge.fromWire('no_info'), TasteFitBadge.noInfo);
  });
}
