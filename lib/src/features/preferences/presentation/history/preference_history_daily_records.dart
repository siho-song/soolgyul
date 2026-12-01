import '../../../../widgets/app_icon_button.dart';
import '../../../../widgets/drink_photo_placeholder.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../../../design/app_feature_layouts.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_tap_slop.dart';
import '../../../../widgets/app_term_tooltip.dart';
import '../../data/preference_history_content.dart';
import '../../../../widgets/app_network_image.dart';

class HistoryDayCard extends StatefulWidget {
  const HistoryDayCard({
    required this.title,
    required this.records,
    required this.onOpenCard,
    super.key,
  });

  final String title;

  final List<HistoryRecord> records;

  /// Opens the saved card of a tapped record by its result id.
  final ValueChanged<String> onOpenCard;

  @override
  State<HistoryDayCard> createState() => _HistoryDayCardState();
}

class _HistoryDayCardState extends State<HistoryDayCard> {
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(
      viewportFraction: _HistoryRecordSlide.pageFraction,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _precachePhotos();
  }

  @override
  void didUpdateWidget(HistoryDayCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.records != widget.records) _precachePhotos();
  }

  /// The carousel builds only the cards in view; every other bottle's photo
  /// downloads now, so a swipe does not wait for one.
  void _precachePhotos() {
    for (final record in widget.records) {
      if (record.imageUrl case final url?) {
        precacheImage(networkImageProvider(url), context, onError: (_, _) {});
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    key: const ValueKey<String>('history-day-card-section'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.sectionTitle,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              '총 ${widget.records.length}개',
              textScaler: TextScaler.noScaling,
              style: AppTextStyles.historyRecordMeta,
            ),
          ],
        ),
        const SizedBox(height: PreferenceLayoutSpacing.sectionToContent),
        LayoutBuilder(
          builder: (context, constraints) {
            final cardWidth =
                constraints.maxWidth * _HistoryRecordSlide.pageFraction -
                _HistoryRecordSlide.gap;
            // Every card is as tall as the day's fullest: stars when one of
            // them is rated, and as many fact lines as the most of them.
            final records = widget.records;
            return SizedBox(
              height: _HistoryRecordSlide.height(
                cardWidth,
                MediaQuery.textScalerOf(context),
                rated: records.any((record) => record.rating != null),
                factLines: records.fold(
                  0,
                  (most, record) => math.max(most, _factsOf(record).length),
                ),
              ),
              child: PageView.builder(
                key: const ValueKey<String>('history-day-carousel'),
                controller: _pageController,
                clipBehavior: Clip.none,
                padEnds: false,
                itemCount: records.length,
                itemBuilder: (context, index) {
                  final record = records[index];
                  // A thin line stands in the gap after each record but the
                  // last, so two records on the paper read apart.
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Expanded(
                        child: _HistoryRecordSlide(
                          record: record,
                          onTap: () => widget.onOpenCard(record.resultId),
                        ),
                      ),
                      SizedBox(
                        width: _HistoryRecordSlide.gap,
                        child: index < records.length - 1
                            ? const Center(
                                child: VerticalDivider(
                                  key: ValueKey<String>('history-record-rule'),
                                  width: 1,
                                  thickness: 1,
                                  color: AppColors.borderSubtle,
                                ),
                              )
                            : null,
                      ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ],
    ),
  );
}

/// What the member wrote of the drinking, each only when written: its name
/// and what was written.
List<(String, String)> _factsOf(HistoryRecord record) => <(String, String)>[
  if (record.price case final price?) ('구매 정보', price.infoLine),
  if (record.companionPlace case final where?) ('누구와 어디서', where),
  if (record.pairing case final pairing?) ('페어링', pairing),
];

class _HistoryRecordSlide extends StatelessWidget {
  const _HistoryRecordSlide({required this.record, required this.onTap});

  final HistoryRecord record;
  final VoidCallback onTap;

  /// The room between two records, which lie on the page with no box; the
  /// thin line stands in its middle.
  static const gap = AppSpacing.xxxl * 2;

  /// How much of the width one record and its gap take; the next record
  /// shows past it.
  static const pageFraction = .88;
  static const _imageAspect = 708 / 459;

  /// A card with the stars when [rated] and [factLines] lines of facts:
  /// photo, name, the kind and time, then those, measured at the reader's
  /// text size.
  static double height(
    double cardWidth,
    TextScaler scaler, {
    required bool rated,
    required int factLines,
  }) {
    double line(TextStyle style) =>
        scaler.scale(style.fontSize!) * (style.height ?? 1);
    final fact = math.max(line(_HistoryFacts.label), line(_HistoryFacts.value));
    return cardWidth / _imageAspect +
        AppSpacing.lg +
        line(AppTextStyles.sectionTitle) +
        AppSpacing.xs +
        line(AppTextStyles.historyRecordMeta) +
        (rated ? AppSpacing.xs + AppSizes.iconSm : 0) +
        (factLines > 0 ? AppSpacing.sm + fact * factLines : 0) +
        // The text's pixel rounding.
        4;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '${record.title} 술결 카드 열기',
    child: GestureDetector(
      key: ValueKey<String>('history-record-${record.resultId}'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          maxHeight: double.infinity,
          child: _slideContent(),
        ),
      ),
    ),
  );

  Widget _slideContent() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Stack(
        children: <Widget>[
          _HistoryRecordImage(record: record),
          if (record.note case final note?)
            Positioned(
              top: AppSpacing.sm,
              right: AppSpacing.sm,
              child: _HistoryNoteButton(resultId: record.resultId, note: note),
            ),
        ],
      ),
      const SizedBox(height: AppSpacing.lg),
      _HistoryRecordDetails(record: record),
    ],
  );
}

/// The bottle's catalog photo, or the category colour when there is none.
class _HistoryRecordImage extends StatelessWidget {
  const _HistoryRecordImage({required this.record});

  final HistoryRecord record;

  @override
  Widget build(BuildContext context) {
    const placeholder = ColoredBox(
      color: AppColors.surfaceCanvas,
      child: DrinkPhotoPlaceholder(),
    );
    final url = record.imageUrl;
    return AspectRatio(
      aspectRatio: _HistoryRecordSlide._imageAspect,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: url == null
            ? placeholder
            : ColoredBox(
                color: AppColors.surfaceCanvas,
                child: Image(
                  image: networkImageProvider(url),
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                  errorBuilder: (_, _, _) => placeholder,
                ),
              ),
      ),
    );
  }
}

/// The reader's 총평, kept off the card: a mark in the photo's corner that
/// opens it in the same balloon as a term's explanation.
class _HistoryNoteButton extends StatelessWidget {
  const _HistoryNoteButton({required this.resultId, required this.note});

  final String resultId;
  final String note;

  @override
  Widget build(BuildContext context) => AppTapSlop(
    // A near miss would open the card under the mark instead.
    slop: const EdgeInsets.all(AppSpacing.s6),
    child: AppIconButton(
      key: ValueKey<String>('history-record-note-$resultId'),
      icon: AppIconAsset.memo,
      tooltip: '총평 보기',
      onPressed: () => showTermTooltip(context, title: '총평', text: note),
      variant: AppIconButtonVariant.floating,
      size: AppIconButtonSize.small,
      tone: AppIconButtonTone.accent,
    ),
  );
}

/// The record's facts only: the name, the kind and time, the stars, then
/// what the member wrote of the drinking, each only when written.
class _HistoryRecordDetails extends StatelessWidget {
  const _HistoryRecordDetails({required this.record});

  final HistoryRecord record;

  @override
  Widget build(BuildContext context) {
    final facts = _factsOf(record);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          record.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.sectionTitle,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          record.meta,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.historyRecordMeta,
        ),
        if (record.rating case final stars?) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          _HistoryStars(
            key: ValueKey<String>('history-record-rating-${record.resultId}'),
            rating: stars,
          ),
        ],
        if (facts.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          _HistoryFacts(
            key: ValueKey<String>('history-record-facts-${record.resultId}'),
            facts: facts,
          ),
        ],
      ],
    );
  }
}

/// The member's stars of five, a half star for a half, the rest as light
/// outlines: as the 테이스팅 노트 draws them.
class _HistoryStars extends StatelessWidget {
  const _HistoryStars({required this.rating, super.key});

  final double rating;

  static const _count = 5;

  AppIconAsset _iconOf(int star) {
    if (rating >= star) return AppIconAsset.starFill;
    if (rating >= star - .5) return AppIconAsset.starHalf;
    return AppIconAsset.star;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: '평점 ${rating % 1 == 0 ? rating.toInt() : rating}점',
    child: ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var star = 1; star <= _count; star++)
            AppIcon(
              _iconOf(star),
              size: AppSizes.iconSm,
              color: _iconOf(star) == AppIconAsset.star
                  ? AppColors.borderStrong
                  : AppColors.actionPrimary,
            ),
        ],
      ),
    ),
  );
}

/// The facts one to a line: the name in small grey, the value beside it,
/// the values lined up.
class _HistoryFacts extends StatelessWidget {
  const _HistoryFacts({required this.facts, super.key});

  final List<(String, String)> facts;

  static const label = AppTextStyles.historyRecordMeta;
  static final value = AppTextStyles.historyRecordMeta.copyWith(
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  @override
  Widget build(BuildContext context) => Table(
    columnWidths: const <int, TableColumnWidth>{
      0: IntrinsicColumnWidth(),
      1: FlexColumnWidth(),
    },
    children: <TableRow>[
      for (final (name, written) in facts)
        TableRow(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.md),
              child: Text(name, maxLines: 1, style: label),
            ),
            Text(
              written,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: value,
            ),
          ],
        ),
    ],
  );
}
