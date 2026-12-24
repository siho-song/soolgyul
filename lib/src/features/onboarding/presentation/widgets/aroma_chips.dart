import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_button.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_sheet.dart';
import '../../adaptive/onboarding_aroma_menu.dart';
import 'aroma_picture.dart';

/// The small aroma chips, wherever aromas are picked: [AromaChips] lays out
/// a list of them, and [AromaFinder] is the row that opens the sheet of
/// every aroma of the drink's menu. Neither holds the selection: the owner
/// hands in a live view of it and changes it in `onToggle`.

/// Small chips in lines, 34 high. A picked one is edged in brown and
/// carries the number of its turn in [selected].
class AromaChips extends StatelessWidget {
  const AromaChips({
    required this.aromas,
    required this.selected,
    required this.onToggle,
    required this.keyPrefix,
    required this.label,
    this.edged = true,
    this.trailing,
    super.key,
  });

  /// The dictionary keys shown, in order.
  final Iterable<String> aromas;

  /// The aromas picked, in the order they were picked.
  final Set<String> selected;
  final ValueChanged<String> onToggle;

  /// What a chip is keyed by before its aroma (`aroma:nose:`); the number
  /// of a picked one is keyed `<prefix><aroma>:turn`.
  final String keyPrefix;

  /// The dictionary word for an aroma.
  final String Function(String key) label;

  /// Whether a chip not picked has an edge; none on a coloured face.
  final bool edged;

  /// What stands on the last line after the chips.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final turns = selected.toList();
    return Wrap(
      spacing: SmallChip.gap,
      children: <Widget>[
        for (final key in aromas)
          SmallChip(
            key: ValueKey<String>('$keyPrefix$key'),
            label: label(key),
            leading: AromaPicture(
              OnboardingAromaChip(key),
              size: aromaChipPictureSize,
            ),
            selected: selected.contains(key),
            edged: edged,
            turn: switch (turns.indexOf(key)) {
              -1 => null,
              final index => index + 1,
            },
            turnKey: ValueKey<String>('$keyPrefix$key:turn'),
            onPressed: () => onToggle(key),
          ),
        ?trailing,
      ],
    );
  }
}

/// One small chip: a picture and a name, or a gauge's name in bold and the
/// words of its step. Four of room above and under it take the tap too.
class SmallChip extends StatelessWidget {
  const SmallChip({
    required this.label,
    required this.selected,
    required this.onPressed,
    this.detail,
    this.leading,
    this.edged = true,
    this.turn,
    this.turnKey,
    this.semanticLabel,
    super.key,
  });

  /// Between two chips of a line.
  static const gap = 5.0;

  final String label;

  /// Written after [label], which is then in bold.
  final String? detail;
  final Widget? leading;
  final bool selected;
  final bool edged;
  final VoidCallback onPressed;

  /// The number on the chip's upper left edge.
  final int? turn;
  final Key? turnKey;

  /// Read out in place of the chip's own words.
  final String? semanticLabel;

  static const _height = 34.0;
  static const _pickedEdge = 2.0;
  static const _turnSize = 18.0;

  static final _text = AppTextStyles.sectionAction.copyWith(
    height: 1.4,
    letterSpacing: -.2,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
  );

  @override
  Widget build(BuildContext context) {
    final edge = selected
        ? AppColors.actionPrimary
        : edged
        ? AppQuestionColors.chipEdge
        : Colors.transparent;
    final chip = Container(
      constraints: const BoxConstraints(minHeight: _height),
      padding: EdgeInsets.only(
        left: leading == null ? AppSpacing.md : AppSpacing.sm,
        right: leading == null ? AppSpacing.md : AppSpacing.s10,
      ),
      decoration: BoxDecoration(
        color: selected ? AppQuestionColors.picked : AppQuestionColors.card,
        borderRadius: BorderRadius.circular(AppRadii.chip),
      ),
      // Painted over the chip, so a thicker edge moves nothing.
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.chip),
        border: Border.all(color: edge, width: selected ? _pickedEdge : 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (leading case final leading?) ...<Widget>[
            leading,
            const SizedBox(width: AppSpacing.xs),
          ],
          Flexible(
            child: Text.rich(
              TextSpan(
                text: label,
                style: _text.copyWith(
                  fontWeight: detail != null
                      ? FontWeight.w700
                      : selected
                      ? FontWeight.w600
                      : null,
                ),
                children: <InlineSpan>[
                  if (detail case final detail?)
                    TextSpan(
                      text: '  $detail',
                      style: _text.copyWith(
                        fontWeight: selected ? FontWeight.w600 : null,
                        color: selected
                            ? AppColors.actionPrimary
                            : AppQuestionColors.quietText,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel ?? (detail == null ? label : '$label $detail'),
      onTap: onPressed,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              chip,
              if (turn case final turn?)
                Positioned(
                  left: -AppSpacing.xs,
                  top: -AppSpacing.s6,
                  child: _Turn(key: turnKey, turn: turn, size: _turnSize),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The number of a picked aroma's turn, in a small brown circle.
class _Turn extends StatelessWidget {
  const _Turn({required this.turn, required this.size, super.key});

  final int turn;
  final double size;

  static final _number = AppTextStyles.shareLabel.copyWith(
    height: 1,
    fontWeight: FontWeight.w700,
    color: AppColors.textOnPrimary,
  );

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: AppColors.actionPrimary,
      shape: BoxShape.circle,
    ),
    child: Text('$turn', textScaler: TextScaler.noScaling, style: _number),
  );
}

/// The row that opens the sheet of the drink's whole aroma menu, and under
/// it the chips of the aromas picked there.
///
/// With [oftenTitle] the sheet begins with the [often] aromas under that
/// heading, and every aroma picked is shown under the row. Without it the
/// owner already shows [often] itself, so both leave them out.
class AromaFinder extends StatefulWidget {
  const AromaFinder({
    required this.title,
    required this.menu,
    required this.often,
    required this.selected,
    required this.onToggle,
    required this.keyPrefix,
    required this.label,
    this.oftenTitle,
    this.note,
    super.key,
  });

  /// On the row and at the head of the sheet: 다른 향 찾기.
  final String title;

  /// A small word after the row's title: 선택.
  final String? note;
  final OnboardingAromaMenu menu;
  final List<String> often;
  final String? oftenTitle;

  /// The aromas picked, in order; read each time the parts are drawn.
  final Set<String> selected;
  final ValueChanged<String> onToggle;

  /// The sheet's chips are keyed `<prefix><aroma>`, those under the row
  /// `picked:<prefix><aroma>`, the row `find:<prefix>`.
  final String keyPrefix;
  final String Function(String key) label;

  @override
  State<AromaFinder> createState() => _AromaFinderState();
}

class _AromaFinderState extends State<AromaFinder> {
  static const _rowHeight = 52.0;
  static const _familyPicture = 24.0;

  static final _note = AppTextStyles.labelSmall.copyWith(
    fontWeight: FontWeight.w500,
    color: AppQuestionColors.chevron,
  );

  void _open() => showAppSheet<void>(
    context: context,
    tall: true,
    builder: (context) => _AromaSheet(finder: widget),
  );

  @override
  Widget build(BuildContext context) {
    final picked = <String>[
      for (final key in widget.selected)
        if (widget.oftenTitle != null || !widget.often.contains(key)) key,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          button: true,
          child: Material(
            color: AppQuestionColors.picked,
            borderRadius: BorderRadius.circular(AppRadii.compactCard),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey<String>('find:${widget.keyPrefix}'),
              onTap: _open,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: _rowHeight),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            text: widget.title,
                            style: AppTextStyles.questionCardTitle,
                            children: <InlineSpan>[
                              if (widget.note case final note?)
                                TextSpan(text: '  $note', style: _note),
                            ],
                          ),
                        ),
                      ),
                      for (final group in widget.menu.groups) ...<Widget>[
                        AromaPicture.ofKey(
                          _facePicture(group, widget.often),
                          size: _familyPicture,
                        )!,
                        const SizedBox(width: AppSpacing.sm),
                      ],
                      const AppIcon(
                        AppIconAsset.next,
                        size: AppSizes.iconXs,
                        color: AppQuestionColors.chevron,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (picked.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.s6),
            child: AromaChips(
              aromas: picked,
              selected: widget.selected,
              onToggle: widget.onToggle,
              keyPrefix: 'picked:${widget.keyPrefix}',
              label: widget.label,
            ),
          ),
      ],
    );
  }
}

/// The picture that stands for a family: its commonest aroma.
String _facePicture(OnboardingAromaGroup group, List<String> often) => group
    .chips
    .map((chip) => chip.key)
    .firstWhere(often.contains, orElse: () => group.chips.first.key);

/// The face of a family of aromas, by the first word of its heading.
Color _familyFace(String title) {
  if (title.startsWith('과일')) return AppQuestionColors.familyFruit;
  if (title.startsWith('달콤') || title.startsWith('쌀·달콤')) {
    return AppQuestionColors.familySweet;
  }
  if (title.startsWith('꽃') || title.startsWith('스모키')) {
    return AppQuestionColors.familyGreen;
  }
  return AppQuestionColors.familyWood;
}

/// Every aroma of the menu, one coloured face a family, over 완료.
class _AromaSheet extends StatefulWidget {
  const _AromaSheet({required this.finder});

  final AromaFinder finder;

  @override
  State<_AromaSheet> createState() => _AromaSheetState();
}

class _AromaSheetState extends State<_AromaSheet> {
  AromaFinder get _finder => widget.finder;

  /// The families opened by their 더 보기, by their place in the menu.
  final _open = <int>{};

  /// How many chips a family shows before its 더 보기.
  static const _closedCount = 8;

  static const _facePictureSize = 24.0;

  void _toggle(String key) {
    _finder.onToggle(key);
    setState(() {});
  }

  Widget _face({
    required String title,
    required List<String> aromas,
    required Color color,
    String? picture,
    int? family,
  }) {
    final count = aromas.where(_finder.selected.contains).length;
    final closed =
        family != null &&
        aromas.length > _closedCount &&
        !_open.contains(family);
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.s10),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s14,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: family == null
            ? Border.all(color: AppQuestionColors.cardEdge)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            header: true,
            child: Row(
              children: <Widget>[
                if (picture case final picture?) ...<Widget>[
                  AromaPicture.ofKey(picture, size: _facePictureSize)!,
                  const SizedBox(width: AppSpacing.s6),
                ],
                Flexible(
                  child: Text.rich(
                    TextSpan(
                      text: title,
                      style: AppTextStyles.questionCardTitle,
                      children: <InlineSpan>[
                        if (count > 0)
                          TextSpan(
                            text: '  $count',
                            style: AppTextStyles.questionCardTitle.copyWith(
                              color: AppColors.actionPrimary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s6),
          AromaChips(
            aromas: closed ? aromas.take(_closedCount) : aromas,
            selected: _finder.selected,
            onToggle: _toggle,
            keyPrefix: _finder.keyPrefix,
            label: _finder.label,
            edged: family == null,
            trailing: closed
                ? _More(
                    key: ValueKey<String>('aroma-more:$family'),
                    onTap: () => setState(() => _open.add(family)),
                  )
                : null,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenX),
          child: Semantics(
            header: true,
            child: Text(_finder.title, style: AppTextStyles.sectionTitle),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Expanded(
          child: SingleChildScrollView(
            key: const ValueKey<String>('aroma-sheet-scroll'),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenX,
              AppSpacing.sm,
              AppSpacing.screenX,
              AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (_finder.oftenTitle case final title?)
                  _face(
                    title: title,
                    aromas: _finder.often,
                    color: AppQuestionColors.card,
                  ),
                for (final (index, group) in _finder.menu.groups.indexed)
                  if ([
                        for (final chip in group.chips)
                          if (!_finder.often.contains(chip.key)) chip.key,
                      ]
                      case final aromas when aromas.isNotEmpty)
                    _face(
                      title: group.title,
                      aromas: aromas,
                      color: _familyFace(group.title),
                      picture: _facePicture(group, _finder.often),
                      family: index,
                    ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenX,
            AppSpacing.sm,
            AppSpacing.screenX,
            AppSpacing.lg,
          ),
          child: AppButton(
            key: const ValueKey<String>('aroma-sheet-done'),
            label: '완료',
            size: AppButtonSize.prominent,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      ],
    ),
  );
}

/// The 더 보기 on the last line of a family's first chips.
class _More extends StatelessWidget {
  const _More({required this.onTap, super.key});

  final VoidCallback onTap;

  static final _text = AppTextStyles.sectionAction.copyWith(
    color: AppColors.actionPrimary,
    fontWeight: FontWeight.w600,
  );

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    expanded: false,
    label: '더 보기',
    onTap: onTap,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.md,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('더 보기', style: _text),
            const SizedBox(width: AppSpacing.xs),
            const AppIcon(
              AppIconAsset.expand,
              size: AppSizes.iconXs,
              color: AppColors.actionPrimary,
            ),
          ],
        ),
      ),
    ),
  );
}
