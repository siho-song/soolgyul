import 'package:flutter/material.dart';

import '../../../../core/sensory/revisit_intent.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';

/// 재음용 의사 as three coloured tiles on one line, each with 결이's face at
/// its lower right: 있음, 애매함, 없음. The one chosen is edged in brown.
class RevisitTiles extends StatelessWidget {
  const RevisitTiles({required this.chosen, required this.onChoose, super.key});

  final RevisitIntent? chosen;
  final ValueChanged<RevisitIntent> onChoose;

  static const _height = 74.0;
  static const _face = 52.0;
  static const _edge = 2.0;

  static (Color, String) _look(RevisitIntent value) => switch (value) {
    RevisitIntent.wantAgain => (AppQuestionColors.again, 'gyeol_smile'),
    RevisitIntent.doNotWantAgain => (AppQuestionColors.notAgain, 'gyeol_frown'),
    _ => (AppQuestionColors.unsure, 'gyeol_neutral'),
  };

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      for (final (index, (value, label))
          in RevisitQuestion.recordOptions.indexed) ...<Widget>[
        if (index > 0) const SizedBox(width: AppSpacing.s10),
        Expanded(child: _tile(value, label)),
      ],
    ],
  );

  Widget _tile(RevisitIntent value, String label) {
    final (color, face) = _look(value);
    return Semantics(
      button: true,
      selected: value == chosen,
      child: GestureDetector(
        key: ValueKey<String>('revisit:${value.name}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => onChoose(value),
        child: Container(
          height: _height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(AppRadii.card),
          ),
          foregroundDecoration: value == chosen
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadii.card),
                  border: Border.all(
                    color: AppColors.actionPrimary,
                    width: _edge,
                  ),
                )
              : null,
          child: Stack(
            children: <Widget>[
              Positioned(
                right: AppSpacing.sm,
                bottom: -AppSpacing.s10,
                child: Image.asset(
                  'assets/mascot/$face.webp',
                  width: _face,
                  height: _face,
                  filterQuality: FilterQuality.medium,
                  excludeFromSemantics: true,
                ),
              ),
              Positioned(
                left: AppSpacing.s14,
                right: AppSpacing.xs,
                top: AppSpacing.md,
                child: Text(
                  label,
                  maxLines: 1,
                  style: AppTextStyles.menuItemTitle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
