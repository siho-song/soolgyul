part of '../taste_card_screen.dart';

// What 노트 수정 is answered with by a touch: the stars, 재음용 의사's three
// tiles, the small chips of 음용 방식 and the day's wheel in a popup.

/// The stars to touch, with the number they make at the right. The left half
/// of a star gives its half; the rating shown, touched again, is taken off.
class _NoteStarsInput extends StatelessWidget {
  const _NoteStarsInput({required this.rating, required this.onChanged});

  /// 0 with none given.
  final double rating;

  /// Called with the stars chosen, or null when they are taken off.
  final ValueChanged<double?> onChanged;

  static const _count = 5;
  static const _size = 30.0;

  /// From one star to the next: apart enough to touch the one meant.
  static const _step = 35.0;

  void _choose(double stars) => onChanged(stars == rating ? null : stars);

  void _touch(TapUpDetails touch) {
    final across = touch.localPosition.dx;
    final star = (across / _step).floor().clamp(0, _count - 1);
    final half = across - star * _step < _size / 2;
    _choose(star + (half ? .5 : 1));
  }

  @override
  Widget build(BuildContext context) {
    final word = rating.toStringAsFixed(1);
    return Row(
      children: <Widget>[
        Semantics(
          slider: true,
          label: '평점',
          value: word,
          increasedValue: (rating + .5).clamp(0, _count).toStringAsFixed(1),
          decreasedValue: (rating - .5).clamp(0, _count).toStringAsFixed(1),
          onIncrease: rating >= _count ? null : () => onChanged(rating + .5),
          onDecrease: rating <= 0
              ? null
              : () => onChanged(rating <= .5 ? null : rating - .5),
          child: GestureDetector(
            key: const ValueKey<String>('taste-card-note-rating'),
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapUp: _touch,
            child: SizedBox(
              width: _step * _count,
              height: AppSizes.minimumTapTarget,
              child: Row(
                children: <Widget>[
                  for (var star = 1; star <= _count; star++)
                    SizedBox(
                      width: _step,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: AppStar(
                          fill: rating >= star
                              ? AppStarFill.full
                              : rating >= star - .5
                              ? AppStarFill.half
                              : AppStarFill.empty,
                          size: _size,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: ExcludeSemantics(
            child: Text(
              word,
              textAlign: TextAlign.end,
              style: AppTextStyles.noteEditRating,
            ),
          ),
        ),
      ],
    );
  }
}

/// 재음용 의사's three answers side by side, each with 결이's face for it.
class _NoteRevisitInput extends StatelessWidget {
  const _NoteRevisitInput({
    required this.shown,
    required this.onChoose,
    super.key,
  });

  /// The answer as it stands; null while there is none.
  final RevisitIntent? shown;
  final ValueChanged<RevisitIntent> onChoose;

  static (Color ground, String face) _lookOf(RevisitIntent intent) =>
      switch (intent) {
        RevisitIntent.wantAgain => (
          AppQuestionColors.again,
          'assets/mascot/gyeol_smile.webp',
        ),
        RevisitIntent.doNotWantAgain => (
          AppQuestionColors.notAgain,
          'assets/mascot/gyeol_frown.webp',
        ),
        RevisitIntent.wouldAcceptAgain || RevisitIntent.unsure => (
          AppQuestionColors.unsure,
          'assets/mascot/gyeol_neutral.webp',
        ),
      };

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      for (final (index, (intent, label))
          in RevisitQuestion.recordOptions.indexed) ...<Widget>[
        if (index > 0) const SizedBox(width: AppSpacing.sm),
        Expanded(child: _tile(intent, label)),
      ],
    ],
  );

  Widget _tile(RevisitIntent intent, String label) {
    const faceSize = 50.0;
    final chosen = intent == shown;
    final (ground, face) = _lookOf(intent);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.noteCard),
      side: chosen ? _chosenBorder : BorderSide.none,
    );
    return Semantics(
      button: true,
      selected: chosen,
      child: GestureDetector(
        key: _noteChipKey('revisit', intent.name),
        behavior: HitTestBehavior.opaque,
        onTap: () => onChoose(intent),
        child: Container(
          height: 74,
          clipBehavior: Clip.antiAlias,
          decoration: ShapeDecoration(color: ground, shape: shape),
          // The edge lies over the face, which runs past the tile's foot.
          foregroundDecoration: ShapeDecoration(shape: shape),
          child: Stack(
            children: <Widget>[
              Positioned(
                right: AppSpacing.sm,
                bottom: -10,
                child: Image.asset(
                  face,
                  width: faceSize,
                  height: faceSize,
                  excludeFromSemantics: true,
                ),
              ),
              Positioned(
                left: AppSpacing.s14,
                top: AppSpacing.md,
                child: Text(label, style: AppTextStyles.noteEditLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The ways of drinking as small chips, each touched on or off: one glass
/// may be drunk several ways.
class _NoteServingInput extends StatelessWidget {
  const _NoteServingInput({
    required this.serving,
    required this.chosen,
    required this.onChanged,
    super.key,
  });

  final TasteCardNoteChoiceViewData serving;
  final List<String> chosen;

  /// Called with the keys left on, in the order the kind lists them.
  final ValueChanged<List<String>> onChanged;

  static const _pictureSize = 18.0;

  void _touch(TasteCardNoteOptionViewData touched) => onChanged(<String>[
    for (final option in serving.options)
      if (chosen.contains(option.key) != (option.key == touched.key))
        option.key,
  ]);

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: SmallChip.gap,
    children: <Widget>[
      for (final option in serving.options)
        SmallChip(
          key: _noteOptionKey(serving, option),
          label: option.chosenLabel,
          leading: switch (servingPicture(option.key)) {
            final picture? => Image.asset(
              picture,
              width: _pictureSize,
              height: _pictureSize,
              excludeFromSemantics: true,
            ),
            null => null,
          },
          selected: chosen.contains(option.key),
          onPressed: () => _touch(option),
        ),
    ],
  );
}

/// The day of buying, written out with its weekday; touched, it opens the
/// wheel.
class _NoteDayField extends StatelessWidget {
  const _NoteDayField({required this.day, required this.onTap});

  final DateTime? day;
  final VoidCallback onTap;

  static const _weekdays = '월화수목금토일';

  @override
  Widget build(BuildContext context) {
    final day = this.day;
    return Semantics(
      button: true,
      label: '구매 날짜',
      child: GestureDetector(
        key: const ValueKey<String>('taste-card-note-purchased_on'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.s14),
          decoration: BoxDecoration(
            color: AppColors.surfacePrimary,
            borderRadius: BorderRadius.circular(AppRadii.control),
            border: Border.all(color: AppQuestionColors.fieldLine),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: day == null
                    ? const Text('선택해 주세요', style: AppTextStyles.noteEditHint)
                    : Text.rich(
                        TextSpan(
                          text: '${day.year}년 ${day.month}월 ${day.day}일',
                          children: <InlineSpan>[
                            TextSpan(
                              text: '  ${_weekdays[day.weekday - 1]}요일',
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ],
                        ),
                        style: AppTextStyles.noteEditField,
                      ),
              ),
              const AppIcon(
                AppIconAsset.calendar,
                size: AppSizes.iconMd,
                color: AppColors.actionPrimary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks for the day of buying on a wheel in a popup in the middle of the
/// screen, no later than today, starting on [day] or today. Gives the day
/// chosen, a null day for 지우기, and null when nothing was changed.
Future<({DateTime? day})?> _showNoteDayPopup(
  BuildContext context,
  DateTime? day,
) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final earliest = DateTime(1900);
  final initial = day == null || day.isAfter(today)
      ? today
      : day.isBefore(earliest)
      ? earliest
      : day;
  var pending = initial;
  return showDialog<({DateTime? day})>(
    context: context,
    builder: (context) => Dialog(
      backgroundColor: AppQuestionColors.card,
      insetPadding: const EdgeInsets.all(AppSpacing.lg),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.compactCard),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.xl,
            AppSpacing.lg,
            AppSpacing.s14,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text('구매 날짜', style: AppTextStyles.noteEditField),
              SizedBox(
                height: 184,
                child: CupertinoDatePicker(
                  key: const ValueKey<String>('taste-card-note-day-wheel'),
                  mode: CupertinoDatePickerMode.date,
                  initialDateTime: initial,
                  minimumDate: earliest,
                  maximumDate: today,
                  onDateTimeChanged: (date) => pending = date,
                ),
              ),
              if (day != null)
                TextButton(
                  key: const ValueKey<String>('taste-card-note-day-clear'),
                  onPressed: () => Navigator.of(context).pop((day: null)),
                  child: const Text('지우기'),
                ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: <Widget>[
                  Expanded(
                    child: AppButton(
                      label: '취소',
                      variant: AppButtonVariant.neutral,
                      size: AppButtonSize.popup,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: AppButton(
                      key: const ValueKey<String>('taste-card-note-day-done'),
                      label: '확인',
                      size: AppButtonSize.popup,
                      onPressed: () =>
                          Navigator.of(context).pop((day: pending)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
