import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_drink_glass.dart';
import '../../../../widgets/kept_text.dart';
import '../../../taste_card/data/taste_card_note_view_data.dart';
import 'aroma_chips.dart';
import 'gyeol_card.dart';

/// The colour kept among [choices], which the glasses of the texture are
/// filled with; null while none is.
Color? lookColour(
  List<TasteCardNoteChoiceViewData> choices,
  Map<String, String> chosen,
) {
  for (final choice in choices) {
    for (final option in choice.options) {
      if (option.swatch case final swatch?
          when option.key == chosen[choice.field]) {
        return Color(swatch);
      }
    }
  }
  return null;
}

/// One choice of a drink's look on a white card, in small glasses with
/// their names under them: the colours five to a line, the textures three.
/// Touching one keeps it; touching the kept one clears it.
class LookPicker extends StatelessWidget {
  const LookPicker({
    required this.choice,
    required this.chosen,
    required this.onChoose,
    this.liquid,
    super.key,
  });

  final TasteCardNoteChoiceViewData choice;

  /// The key of the option kept; null with none.
  final String? chosen;

  /// Called with the option's key, or null when the kept one is cleared.
  final ValueChanged<String?> onChoose;

  /// What the glasses of a texture hold; amber where none is given.
  final Color? liquid;

  static const _colourColumns = 5;
  static const _textureColumns = 3;

  static const _legs = <String, DrinkLegs>{
    'legs_light': DrinkLegs.none,
    'legs_medium': DrinkLegs.thin,
    'legs_heavy': DrinkLegs.thick,
  };

  /// How far the cloud of a 탁주 whitens the glass.
  static const _clouds = <String, Color>{
    'sediment_low': AppQuestionColors.cloudLow,
    'sediment_mid': AppQuestionColors.cloudMid,
    'sediment_high': AppQuestionColors.cloudHigh,
  };

  /// The glass that shows [option]; null for one this app cannot draw.
  Widget? _glass(TasteCardNoteOptionViewData option) =>
      glassOf(option, liquid: liquid);

  /// The glass that shows [option], a texture's holding [liquid]; null for
  /// one this app cannot draw.
  static Widget? glassOf(
    TasteCardNoteOptionViewData option, {
    Color? liquid,
    double height = 40,
  }) {
    if (option.swatch case final swatch?) {
      return AppDrinkGlass(color: Color(swatch), height: height);
    }
    if (_legs[option.icon] case final legs?) {
      return AppDrinkGlass(
        color: liquid ?? AppDrinkGlass.amber,
        legs: legs,
        height: height,
      );
    }
    if (_clouds[option.icon] case final cloud?) {
      return AppDrinkGlass(color: cloud, height: height);
    }
    return null;
  }

  Key _key(TasteCardNoteOptionViewData option) =>
      ValueKey<String>('taste-card-note-option-${choice.field}-${option.key}');

  void _touch(TasteCardNoteOptionViewData option) =>
      onChoose(option.key == chosen ? null : option.key);

  Widget _glasses() {
    final columns = choice.options.any((option) => option.swatch != null)
        ? _colourColumns
        : _textureColumns;
    final options = choice.options;
    return Column(
      children: <Widget>[
        for (var start = 0; start < options.length; start += columns)
          Padding(
            padding: EdgeInsets.only(top: start == 0 ? 0 : AppSpacing.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (var at = start; at < start + columns; at++) ...<Widget>[
                  if (at > start) const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: at < options.length
                        ? _LookOption(
                            key: _key(options[at]),
                            label: options[at].label,
                            glass: _glass(options[at])!,
                            chosen: options[at].key == chosen,
                            onTap: () => _touch(options[at]),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: questionCardDecoration,
    child: choice.options.every((option) => _glass(option) != null)
        ? _glasses()
        : Wrap(
            spacing: SmallChip.gap,
            children: <Widget>[
              for (final option in choice.options)
                SmallChip(
                  key: _key(option),
                  label: option.label,
                  selected: option.key == chosen,
                  onPressed: () => _touch(option),
                ),
            ],
          ),
  );
}

/// A small glass over its name; the kept one on a brown-edged face.
class _LookOption extends StatelessWidget {
  const _LookOption({
    required this.label,
    required this.glass,
    required this.chosen,
    required this.onTap,
    super.key,
  });

  final String label;
  final Widget glass;
  final bool chosen;
  final VoidCallback onTap;

  static const _edge = 1.5;

  /// A name grows with the reader's text only this far: five stand on a
  /// line of a narrow phone.
  static const _largestNameScale = 1.2;

  static final _name = AppTextStyles.labelSmall.copyWith(
    fontWeight: FontWeight.w500,
    letterSpacing: -.36,
    color: AppColors.textPrimary,
  );

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: chosen,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppDurations.fast,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xxs,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: chosen ? AppQuestionColors.picked : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadii.socialCard),
          border: Border.all(
            color: chosen ? AppColors.actionPrimary : Colors.transparent,
            width: _edge,
          ),
        ),
        child: Column(
          children: <Widget>[
            glass,
            const SizedBox(height: AppSpacing.sm),
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: _largestNameScale,
              child: KeptText(
                label,
                textAlign: TextAlign.center,
                style: chosen
                    ? _name.copyWith(fontWeight: FontWeight.w700)
                    : _name,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
