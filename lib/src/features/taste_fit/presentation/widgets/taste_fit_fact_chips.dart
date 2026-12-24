import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../widgets/app_chip.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_term_tooltip.dart';
import '../../../glossary/presentation/widgets/save_term_button.dart';
import '../../data/taste_fit_verdict.dart';

/// Producer, grape, region and process as chips under the verdict, two rows
/// at most: the rest wait behind a +N that lays them all out. A
/// chip with an explanation carries an ⓘ mark and opens the explanation in a
/// balloon whose tail points at the chip; the chip stays filled while the
/// balloon is open. A chip without an explanation stays plain. On the page
/// the chips sit on white, edged in a hairline, so the sand of the page
/// does not stack behind them.
class TasteFitFactChips extends StatefulWidget {
  const TasteFitFactChips({required this.facts, super.key});

  final List<TasteFitFact> facts;

  static String kindLabel(TasteFitFactKind kind) => switch (kind) {
    TasteFitFactKind.producer => '생산자',
    TasteFitFactKind.grape => '품종',
    TasteFitFactKind.region => '산지',
    TasteFitFactKind.process => '제조·숙성',
    TasteFitFactKind.unknown => '정보',
  };

  @override
  State<TasteFitFactChips> createState() => _TasteFitFactChipsState();
}

class _TasteFitFactChipsState extends State<TasteFitFactChips> {
  TasteFitFact? _open;

  Future<void> _show(BuildContext chipContext, TasteFitFact fact) async {
    setState(() => _open = fact);
    await showTermTooltip(
      chipContext,
      title: fact.label,
      kind: TasteFitFactChips.kindLabel(fact.kind),
      text: fact.description!,
      headerAction: saveTermAction(chipContext, fact.key),
    );
    if (mounted) setState(() => _open = null);
  }

  static const _rows = 2;
  static const _gap = AppSpacing.xs;
  static const _foldLabel = '접기';

  bool _unfolded = false;

  /// How many chips of [widths] stand in [_rows] rows of [width], with one
  /// [last] wide after them.
  static int _fitting(List<double> widths, double width, {double? last}) {
    bool fits(int count) {
      var row = 1;
      var x = 0.0;
      for (final chip in <double>[...widths.take(count), ?last]) {
        if (x > 0 && x + chip > width) {
          row++;
          x = 0;
        }
        x += chip + _gap;
      }
      return row <= _rows;
    }

    var count = widths.length;
    while (count > 0 && !fits(count)) {
      count--;
    }
    return count;
  }

  Widget _chip(TasteFitFact fact) => Builder(
    key: ValueKey<String>('taste-fit-fact-${fact.kind.wire}-${fact.label}'),
    builder: (chipContext) {
      final open = identical(_open, fact);
      return AppChip(
        label: fact.label,
        variant: AppChipVariant.card,
        size: AppChipSize.compact,
        tone: open ? AppChipTone.brand : AppChipTone.neutral,
        selected: open,
        trailingIcon: fact.description == null ? null : AppIconAsset.info,
        onPressed: fact.description == null
            ? null
            : () => _show(chipContext, fact),
      );
    },
  );

  Widget _fold(String label) => AppChip(
    key: const ValueKey<String>('taste-fit-facts-more'),
    label: label,
    variant: AppChipVariant.flat,
    size: AppChipSize.compact,
    onPressed: () => setState(() => _unfolded = !_unfolded),
  );

  @override
  Widget build(BuildContext context) {
    final facts = widget.facts;
    if (facts.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final widths = <double>[
          for (final fact in facts)
            AppChip.widthOf(
              context,
              fact.label,
              size: AppChipSize.compact,
              trailingIcon: fact.description != null,
            ),
        ];
        final whole = _fitting(widths, width) == facts.length;
        final shown = whole || _unfolded
            ? facts.length
            : _fitting(
                widths,
                width,
                last: AppChip.widthOf(
                  context,
                  '+${facts.length}',
                  size: AppChipSize.compact,
                ),
              );
        final left = facts.length - shown;
        return Wrap(
          // A chip with help text is as tall as a tap target; the others
          // centre on it instead of hanging from the top of the row.
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: _gap,
          children: <Widget>[
            for (final fact in facts.take(shown)) _chip(fact),
            if (!whole)
              Semantics(
                label: _unfolded ? null : '정보 $left개 더 보기',
                excludeSemantics: !_unfolded,
                button: true,
                onTap: _unfolded
                    ? null
                    : () => setState(() => _unfolded = true),
                child: _fold(_unfolded ? _foldLabel : '+$left'),
              ),
          ],
        );
      },
    );
  }
}
