part of '../taste_card_screen.dart';

// What the owner wrote of the bottle, in one card under it: 총평 under a
// quotation mark, how it was drunk, with what and with whom, and on the
// band at its foot the price, 재음용 의사 and where and when it was bought.

/// The owner's card: what is written as it reads, what is not as its name
/// and [_NoteHead.blank], which a touch opens the form on.
class _NoteMine extends StatelessWidget {
  const _NoteMine({
    required this.note,
    required TastingNote this.written,
    required this.servings,
    required this.memo,
    required this.price,
    required this.onWrite,
  });

  /// A card with no record of the reader's own: only what was answered.
  const _NoteMine.visitor({required this.note, required this.price})
    : written = null,
      servings = const <String>[],
      memo = null,
      onWrite = null;

  final TasteCardNoteViewData note;
  final TastingNote? written;

  /// The keys of the ways it was drunk.
  final Iterable<String> servings;
  final String? memo;
  final RecordPrice? price;
  final VoidCallback? onWrite;

  static const _side = 20.0;

  @override
  Widget build(BuildContext context) => _NoteCard(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(_side, 22, _side, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Align(
                alignment: Alignment.centerLeft,
                child: SvgPicture.string(_quote, width: 22, height: 16),
              ),
              const SizedBox(height: AppSpacing.s10),
              _overall(),
              if (written case final written?) ..._occasion(written),
            ],
          ),
        ),
        _band(),
      ],
    ),
  );

  Widget _overall() {
    const key = ValueKey<String>('taste-card-note-memo-overall');
    final memo = this.memo;
    if (memo != null && memo.isNotEmpty) {
      return KeptText(memo, key: key, style: NoteSheetText.overall);
    }
    if (written == null) {
      return KeptText(
        '총평은 아직 적지 않으셨어요',
        key: key,
        style: NoteSheetText.overall.copyWith(color: NoteSheetText.quiet),
      );
    }
    return _blank(key, '총평');
  }

  /// 음용 방식, 페어링 and 누구와 어디서.
  List<Widget> _occasion(TastingNote written) => <Widget>[
    const SizedBox(height: AppSpacing.md),
    if (note.serving case final serving?) _serving(serving),
    _line('pairing', '페어링', AppIconAsset.pairing, written.pairing),
    _line(
      'companion_place',
      '누구와 어디서',
      AppIconAsset.friends,
      written.companionPlace,
    ),
  ];

  Widget _serving(TasteCardNoteChoiceViewData serving) {
    const key = ValueKey<String>('taste-card-note-serving');
    final ways = <TasteCardNoteOptionViewData>[
      for (final option in serving.options)
        if (servings.contains(option.key)) option,
    ];
    if (ways.isEmpty) {
      return _blank(key, serving.label, icon: _servingIcon(serving));
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Wrap(
        key: key,
        spacing: AppSpacing.s6,
        runSpacing: AppSpacing.s6,
        children: <Widget>[
          for (final way in ways) _NoteServingChip(option: way),
        ],
      ),
    );
  }

  /// The picture before a blank 음용 방식: the kind's first way that has one.
  static Widget? _servingIcon(TasteCardNoteChoiceViewData serving) {
    for (final option in serving.options) {
      if (servingPicture(option.key) case final picture?) {
        return Image.asset(
          picture,
          width: AppSizes.iconMd,
          height: AppSizes.iconMd,
          excludeFromSemantics: true,
        );
      }
    }
    return null;
  }

  Widget _line(String field, String label, AppIconAsset icon, String? value) {
    final key = ValueKey<String>('taste-card-note-$field');
    final picture = AppIcon(
      icon,
      size: AppSizes.iconMd,
      color: AppColors.actionPrimary,
    );
    if (value == null || value.isEmpty) {
      return _blank(key, label, icon: picture);
    }
    return Semantics(
      key: key,
      label: label,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xxs),
              child: picture,
            ),
            const SizedBox(width: AppSpacing.s10),
            Expanded(child: KeptText(value, style: NoteSheetText.line)),
          ],
        ),
      ),
    );
  }

  Widget _blank(Key key, String label, {Widget? icon}) => _NoteBlank(
    key: key,
    label: label,
    icon: icon,
    // The names under one another start their blanks on one line.
    nameWidth: icon == null ? null : 88,
    onWrite: onWrite,
  );

  /// The foot of the card: the price and 재음용 의사 side by side, then
  /// where and when it was bought.
  Widget _band() {
    final amount = price?.amount;
    final place = price?.place;
    final day = written?.purchasedOn;
    return ColoredBox(
      color: AppColors.socialBottleStrip,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: _side,
          vertical: AppSpacing.s6,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSizes.minimumTapTarget,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: AppSpacing.s10,
                children: <Widget>[
                  Flexible(child: _price(amount)),
                  Flexible(child: _NoteRevisit(label: _noteRevisitLabel(note))),
                ],
              ),
            ),
            if (place != null || day != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s10),
                child: Wrap(
                  children: <Widget>[
                    if (place != null)
                      KeptText(
                        place,
                        key: const ValueKey<String>('taste-card-note-place'),
                        style: NoteSheetText.bought,
                      ),
                    if (place != null && day != null)
                      Text(' · ', style: NoteSheetText.bought),
                    if (day != null)
                      Text(
                        dotDay(day),
                        key: const ValueKey<String>(
                          'taste-card-note-purchased_on',
                        ),
                        style: NoteSheetText.bought,
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _price(int? amount) {
    const key = ValueKey<String>('taste-card-note-price');
    if (amount != null) {
      return Text(
        '${formatWon(amount)}원',
        key: key,
        style: NoteSheetText.price,
      );
    }
    if (written == null) return const SizedBox.shrink();
    return _blank(key, '구매 가격');
  }

  static const _quote =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 28 20">'
      '<path fill="#D9B98F" d="M0 20V11C0 4.5 3.6 .8 10 0V4.2C6.8 5 5.4 6.8 '
      '5.3 9.4H10.4V20ZM15.6 20V11C15.6 4.5 19.2 .8 25.6 0V4.2C22.4 5 21 6.8 '
      '20.9 9.4H26V20Z"/></svg>';
}

/// An entry nobody wrote: its name and [_NoteHead.blank]. With [onWrite] a
/// touch opens the form.
class _NoteBlank extends StatelessWidget {
  const _NoteBlank({
    required this.label,
    required this.onWrite,
    this.icon,
    this.nameWidth,
    super.key,
  });

  final String label;
  final Widget? icon;
  final double? nameWidth;
  final VoidCallback? onWrite;

  @override
  Widget build(BuildContext context) {
    final name = Text(label, style: NoteSheetText.blankName);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.minimumTapTarget),
      child: Row(
        children: <Widget>[
          if (icon case final icon?) ...<Widget>[
            icon,
            const SizedBox(width: AppSpacing.s10),
          ],
          if (nameWidth case final width?)
            ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: MediaQuery.textScalerOf(context).scale(width),
              ),
              child: name,
            )
          else
            Flexible(child: name),
          const SizedBox(width: AppSpacing.s14),
          Text(_NoteHead.blank, style: NoteSheetText.blankMark),
        ],
      ),
    );
    if (onWrite == null) {
      return Semantics(
        label: '$label 적지 않음',
        excludeSemantics: true,
        child: row,
      );
    }
    return Semantics(
      button: true,
      label: '$label 적기',
      excludeSemantics: true,
      onTap: onWrite,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onWrite,
        child: row,
      ),
    );
  }
}

/// A way it was drunk: its small picture and its short name on a beige pill.
class _NoteServingChip extends StatelessWidget {
  const _NoteServingChip({required this.option});

  final TasteCardNoteOptionViewData option;

  static const _pictureSize = 18.0;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 36),
    padding: const EdgeInsets.fromLTRB(9, AppSpacing.xs, 13, AppSpacing.xs),
    decoration: BoxDecoration(
      color: AppColors.warmSand,
      borderRadius: BorderRadius.circular(AppRadii.chip),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (servingPicture(option.key) case final picture?) ...<Widget>[
          Image.asset(
            picture,
            width: _pictureSize,
            height: _pictureSize,
            excludeFromSemantics: true,
          ),
          const SizedBox(width: AppSpacing.s6),
        ],
        Flexible(
          child: Text(option.chosenLabel, style: NoteSheetText.factValue),
        ),
      ],
    ),
  );
}

/// 재음용 의사 with its answer: a filled pink heart for 있음, an empty one
/// for the others.
class _NoteRevisit extends StatelessWidget {
  const _NoteRevisit({required this.label});

  final String? label;

  static const _emptyHeart =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
      '<path fill="none" stroke="#654434" stroke-width="1.5" '
      'stroke-linejoin="round" d="M12 19.5C12 19.5 4 14.8 4 9.3C4 6.8 5.9 5 '
      '8.2 5C9.8 5 11.2 5.9 12 7.2C12.8 5.9 14.2 5 15.8 5C18.1 5 20 6.8 20 '
      '9.3C20 14.8 12 19.5 12 19.5Z"/></svg>';

  @override
  Widget build(BuildContext context) => Row(
    key: const ValueKey<String>('taste-card-note-revisit'),
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      if (label == RevisitQuestion.recordLabel(RevisitIntent.wantAgain))
        const AppColourIcon(AppColourIconAsset.heart)
      else
        SvgPicture.string(
          _emptyHeart,
          width: AppSizes.iconSm,
          height: AppSizes.iconSm,
        ),
      const SizedBox(width: AppSpacing.xs),
      Text('재음용 의사 ', style: NoteSheetText.revisit),
      Flexible(
        child: KeptText(label ?? _NoteHead.blank, style: NoteSheetText.revisit),
      ),
    ],
  );
}
