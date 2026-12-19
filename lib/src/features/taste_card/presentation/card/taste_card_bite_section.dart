part of '../taste_card_screen.dart';

// 술결 한입 on one sheet: 기록한 술, 별명, 태그와 요약 한 줄, on the web the
// visitor's ranking, then the numbered sections: 잘 맞았던 이유, 아쉬웠던 이유.

class _BiteSection extends StatelessWidget {
  const _BiteSection({
    required this.bite,
    required this.reasons,
    required this.product,
    required this.recordedAt,
    this.recordPrice,
    this.ranking,
  });

  final TasteCardBiteViewData bite;
  final List<_Reasons> reasons;
  final TasteCardProductViewData product;
  final DateTime? recordedAt;
  final RecordPriceEditor? recordPrice;

  /// The web visitor's ranking, under the summary; null in the app.
  final Widget? ranking;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey<String>('taste-card-bite'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _TasteSummaryCard(
          bite: bite,
          reasons: reasons,
          product: product,
          recordedAt: recordedAt,
          recordPrice: recordPrice,
          ranking: ranking,
        ),
      ],
    );
  }
}

/// What both halves of 술결 한입 sit in: the page itself, no box, the text
/// in line with the page's sides.
class _CardBox extends StatelessWidget {
  const _CardBox({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppLayout.contentHorizontalPadding,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

abstract final class _BiteText {
  static const title = AppTextStyle(
    fontSize: 22,
    height: 1.5,
    fontWeight: FontWeight.w600,
    color: _TasteCardColors.wineDeep,
  );
  static const body = AppTextStyle(
    fontSize: 15,
    height: 1.75,
    color: _TasteCardColors.inkSoft,
  );
}

class _TasteSummaryCard extends StatelessWidget {
  const _TasteSummaryCard({
    required this.bite,
    required this.reasons,
    required this.product,
    required this.recordedAt,
    this.recordPrice,
    this.ranking,
  });

  final TasteCardBiteViewData bite;
  final List<_Reasons> reasons;
  final TasteCardProductViewData product;
  final DateTime? recordedAt;
  final RecordPriceEditor? recordPrice;

  /// The web visitor's ranking, under the summary; null in the app.
  final Widget? ranking;

  @override
  Widget build(BuildContext context) {
    return _CardBox(
      children: <Widget>[
        _DrinkHeader(
          product: product,
          recordedAt: recordedAt,
          recordPrice: recordPrice,
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Divider(height: 1, color: _TasteCardColors.ticketLine),
        ),
        KeptText(
          bite.nickname,
          key: const ValueKey<String>('taste-card-nickname'),
          style: _BiteText.title,
        ),
        if (bite.tags.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          Wrap(
            key: const ValueKey<String>('taste-card-tags'),
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final tag in bite.tags) _SummaryTag(tag: tag),
            ],
          ),
        ],
        // The tags said as one line, then the reasons at length.
        const SizedBox(height: 14),
        _EmphasizedText(
          bite.summary,
          key: const ValueKey<String>('taste-card-summary'),
          style: _BiteText.body,
        ),
        if (ranking case final ranking?) ...<Widget>[
          const SizedBox(height: 28),
          ranking,
        ],
        for (final (index, section) in reasons.indexed)
          _ReasonSection(
            sectionKey: section.key,
            number: '0${index + 1}',
            label: section.label,
            paragraphs: section.paragraphs,
          ),
      ],
    );
  }
}

/// One 핵심 요약 tag: #체리향, then the kind's icon (heart, arrow, prohibit,
/// check). The text is grey; the icon is red for liked and burden, else ink.
/// A tag the dictionary explains is underlined like a word in the prose and opens
/// the same balloon.
class _SummaryTag extends StatelessWidget {
  const _SummaryTag({required this.tag});

  final TasteCardTagViewData tag;

  @override
  Widget build(BuildContext context) {
    final chip = PaperChip(
      text: '#${tag.label}',
      icon: tasteCardTagIcons[tag.kind]!,
      iconColor: _tagIconColor(tag.kind),
      explained: tag.term != null,
    );
    final term = tag.term;
    if (term == null) return chip;
    return Builder(
      builder: (context) => GestureDetector(
        key: ValueKey<String>('taste-card-tag-term-${tag.label}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => showTermTooltip(
          context,
          title: term.label,
          kind: term.kind,
          text: term.description,
          headerAction: saveTermAction(context, term.key),
        ),
        child: chip,
      ),
    );
  }
}
