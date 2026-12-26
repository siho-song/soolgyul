import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_knob_gauge.dart';
import '../../../../widgets/kept_text.dart';
import '../../data/my_taste_gateway.dart';
import '../../data/my_taste_words.dart';

/// A white card under the nickname: its heading, then [child].
class _TasteCard extends StatelessWidget {
  const _TasteCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.surfaceCard,
      borderRadius: BorderRadius.circular(AppRadii.listCard),
      border: Border.all(color: AppColors.borderSubtle),
      boxShadow: AppShadows.card,
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          KeptText(title, style: AppTextStyles.tasteHeading),
          const SizedBox(height: AppSpacing.md),
          child,
        ],
      ),
    ),
  );
}

/// The taste in a sentence, and on each gauge the steps the member liked and
/// the ones they minded.
class TasteGaugeCard extends StatelessWidget {
  const TasteGaugeCard({
    required this.headline,
    required this.gauges,
    super.key,
  });

  final String headline;
  final List<TasteRange> gauges;

  @override
  Widget build(BuildContext context) {
    // A knob says itself where it stands; a band and a ring are explained.
    final bands = gauges.any(
      (gauge) => switch (gauge.liked) {
        final liked? => liked.from < liked.to,
        null => false,
      },
    );
    final minded = gauges.any((gauge) => gauge.minded.isNotEmpty);
    return _TasteCard(
      title: headline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final gauge in gauges) _GaugeLine(gauge: gauge),
          if (bands || minded)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Wrap(
                spacing: AppSpacing.s14,
                runSpacing: AppSpacing.xs,
                children: <Widget>[
                  if (bands)
                    const _Legend(mark: _BandMark(), label: MyTasteWords.liked),
                  if (minded)
                    const _Legend(
                      mark: _RingMark(),
                      label: MyTasteWords.minded,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _GaugeLine extends StatelessWidget {
  const _GaugeLine({required this.gauge});

  final TasteRange gauge;

  static const _height = 32.0;
  static const _name = 34.0;
  static const _low = 48.0;
  static const _high = 58.0;

  /// The liked side starts this far from the middle step.
  static const _side = .5;

  @override
  Widget build(BuildContext context) {
    final liked = gauge.liked;
    final middle = (AppKnobGauge.steps + 1) / 2;
    final at = liked == null ? middle : (liked.from + liked.to) / 2;
    final (low, high) = switch (gauge.ends) {
      [final low, final high] => (low, high),
      _ => ('', ''),
    };
    return Semantics(
      label: _readOut(low, high),
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: _height),
        child: Row(
          children: <Widget>[
            _Word(
              gauge.label,
              width: _name,
              alignment: Alignment.centerLeft,
              style: AppTextStyles.tasteLine.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            _Word(
              low,
              width: _low,
              alignment: Alignment.centerRight,
              style: _end(bold: at <= middle - _side),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: AppRangeBar(
                liked: liked == null ? null : (liked.from, liked.to),
                minded: gauge.minded,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            _Word(
              high,
              width: _high,
              alignment: Alignment.centerLeft,
              style: _end(bold: at >= middle + _side),
            ),
          ],
        ),
      ),
    );
  }

  static TextStyle _end({required bool bold}) => bold
      ? AppTextStyles.tasteSmall.copyWith(
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        )
      : AppTextStyles.tasteSmall;

  /// 단맛, 드라이에서 스위트까지 5단계 중 좋아하신 자리 3에서 5, 아쉬워하신 자리 1.
  String _readOut(String low, String high) {
    final between = low.isEmpty ? '' : '$low부터 $high까지 ';
    return <String>[
      gauge.label,
      '$between${AppKnobGauge.steps}단계',
      if (gauge.liked case final liked?)
        liked.from == liked.to
            ? '${MyTasteWords.liked} ${liked.from}'
            : '${MyTasteWords.liked} ${liked.from}에서 ${liked.to}',
      if (gauge.minded.isNotEmpty)
        '${MyTasteWords.minded} ${gauge.minded.join(', ')}',
    ].join(', ');
  }
}

/// A word in a column of its own [width], drawn smaller where it is longer.
class _Word extends StatelessWidget {
  const _Word(
    this.text, {
    required this.width,
    required this.alignment,
    required this.style,
  });

  final String text;
  final double width;
  final Alignment alignment;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: Text(text, maxLines: 1, style: style),
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend({required this.mark, required this.label});

  final Widget mark;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      mark,
      const SizedBox(width: AppSpacing.s6),
      Text(label, style: AppTextStyles.tasteSmall),
    ],
  );
}

class _BandMark extends StatelessWidget {
  const _BandMark();

  @override
  Widget build(BuildContext context) => Container(
    width: AppSpacing.xl,
    height: AppSpacing.sm,
    decoration: const ShapeDecoration(
      color: AppColors.actionPrimary,
      shape: StadiumBorder(),
    ),
  );
}

class _RingMark extends StatelessWidget {
  const _RingMark();

  @override
  Widget build(BuildContext context) => Container(
    width: AppSpacing.md,
    height: AppSpacing.md,
    decoration: BoxDecoration(
      color: AppQuestionColors.gaugeMindedFill,
      shape: BoxShape.circle,
      border: Border.all(color: AppQuestionColors.gaugeMinded, width: 2),
    ),
  );
}

/// The aromas the member is drawn to, five to a row.
class TasteAromaCard extends StatelessWidget {
  const TasteAromaCard({required this.title, required this.aromas, super.key});

  final String title;
  final List<TasteAroma> aromas;

  static const _columns = 5;
  static const _picture = 32.0;

  @override
  Widget build(BuildContext context) => _TasteCard(
    title: title,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (var column = 0; column < _columns; column++)
          Expanded(
            child: column < aromas.length
                ? _aroma(aromas[column])
                : const SizedBox.shrink(),
          ),
      ],
    ),
  );

  Widget _aroma(TasteAroma aroma) => Column(
    children: <Widget>[
      Image.asset(
        'assets/icons/aromas/${aroma.key}.webp',
        width: _picture,
        height: _picture,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
        // A word the server learnt after this app was built has no picture.
        errorBuilder: (_, _, _) => const SizedBox.square(dimension: _picture),
      ),
      const SizedBox(height: AppSpacing.xs),
      KeptText(
        aroma.label,
        textAlign: TextAlign.center,
        style: AppTextStyles.tasteSmall.copyWith(
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
    ],
  );
}
