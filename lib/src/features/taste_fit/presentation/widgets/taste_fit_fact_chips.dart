import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../widgets/app_chip.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_term_tooltip.dart';
import '../../../glossary/presentation/widgets/save_term_button.dart';
import '../../data/taste_fit_verdict.dart';

/// Producer, grape, region and process as chips under the product name. A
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

  @override
  Widget build(BuildContext context) {
    if (widget.facts.isEmpty) return const SizedBox.shrink();
    return Wrap(
      alignment: WrapAlignment.center,
      // A chip with help text is as tall as a tap target; the others centre
      // on it instead of hanging from the top of the row.
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: <Widget>[
        for (final fact in widget.facts)
          Builder(
            key: ValueKey<String>(
              'taste-fit-fact-${fact.kind.wire}-${fact.label}',
            ),
            builder: (chipContext) {
              final open = identical(_open, fact);
              return AppChip(
                label: fact.label,
                variant: AppChipVariant.card,
                size: AppChipSize.compact,
                tone: open ? AppChipTone.brand : AppChipTone.neutral,
                selected: open,
                trailingIcon: fact.description == null
                    ? null
                    : AppIconAsset.info,
                onPressed: fact.description == null
                    ? null
                    : () => _show(chipContext, fact),
              );
            },
          ),
      ],
    );
  }
}
