import 'package:flutter/material.dart';
import '../../../../design/app_feature_layouts.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_network_image.dart';
import '../../../../widgets/app_star_rating.dart';
import '../../../../widgets/app_surface.dart';
import '../../../../widgets/kept_text.dart';
import '../../data/preference_history_content.dart';
import 'history_kind_picture.dart';

/// The records of the month or of one day, newest first: one white card,
/// one row to a bottle.
class HistoryDayCard extends StatelessWidget {
  const HistoryDayCard({
    required this.title,
    required this.records,
    required this.onOpenCard,
    this.wholeMonth = false,
    super.key,
  });

  final String title;

  /// Oldest first, as they are loaded.
  final List<HistoryRecord> records;

  /// Opens the saved card of a tapped record by its result id.
  final ValueChanged<String> onOpenCard;

  /// A month's rows give the day in place of the kind, and one line of the
  /// 총평; a single day's give the kind and up to three lines.
  final bool wholeMonth;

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
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.sectionTitle,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              '총 ${records.length}개',
              textScaler: TextScaler.noScaling,
              style: AppTextStyles.historyRecordMeta,
            ),
          ],
        ),
        const SizedBox(height: PreferenceLayoutSpacing.sectionToContent),
        AppSurface(
          borderRadius: AppRadii.largeCard,
          boxShadow: AppShadows.card,
          child: Material(
            type: MaterialType.transparency,
            borderRadius: BorderRadius.circular(AppRadii.largeCard),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: <Widget>[
                for (final (index, record)
                    in records.reversed.indexed) ...<Widget>[
                  if (index > 0)
                    const Divider(
                      height: 1,
                      indent: AppSpacing.s14,
                      endIndent: AppSpacing.s14,
                      color: AppColors.borderSubtle,
                    ),
                  _HistoryRecordRow(
                    record: record,
                    wholeMonth: wholeMonth,
                    onTap: () => onOpenCard(record.resultId),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// One bottle: its photo, then the name, the facts on one line and the
/// 총평, each only when written.
class _HistoryRecordRow extends StatelessWidget {
  const _HistoryRecordRow({
    required this.record,
    required this.wholeMonth,
    required this.onTap,
  });

  final HistoryRecord record;
  final bool wholeMonth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final note = record.note;
    return Semantics(
      button: true,
      label: '${record.title} 한잔 카드 열기',
      child: InkWell(
        key: ValueKey<String>('history-record-${record.resultId}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s14),
          child: Row(
            // A long 총평 stands beside the photo from its top edge.
            crossAxisAlignment: !wholeMonth && note != null
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: <Widget>[
              _HistoryRecordImage(record: record),
              const SizedBox(width: AppSpacing.s14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    KeptText(
                      record.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.cardTitle,
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    _HistoryRecordFacts(record: record, wholeMonth: wholeMonth),
                    if (note != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.xxs),
                      KeptText(
                        note,
                        key: ValueKey<String>(
                          'history-record-note-${record.resultId}',
                        ),
                        maxLines: wholeMonth ? 1 : 3,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodyMuted.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The bottle's catalog photo, uncut, or its kind's picture when there is
/// none.
class _HistoryRecordImage extends StatelessWidget {
  const _HistoryRecordImage({required this.record});

  final HistoryRecord record;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: historyKindSurface(record.type),
      child: Center(child: HistoryKindPicture(type: record.type, size: 34)),
    );
    final url = record.imageUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.md),
      child: SizedBox(
        width: 56,
        height: 70,
        child: url == null
            ? placeholder
            : ColoredBox(
                color: AppColors.surfaceSoft,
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

/// '★ 3.5 · 위스키 · 혼자 집에서' on one line, cut short when long.
class _HistoryRecordFacts extends StatelessWidget {
  const _HistoryRecordFacts({required this.record, required this.wholeMonth});

  final HistoryRecord record;
  final bool wholeMonth;

  @override
  Widget build(BuildContext context) {
    final at = record.recordedAt;
    final rating = record.rating;
    final facts = <String>[
      wholeMonth ? '${at.month}월 ${at.day}일' : record.categoryLabel,
      ?record.companionPlace,
    ].join(' · ');
    final stars = rating == null ? null : AppStarRating.ratingLabel(rating);
    return Row(
      children: <Widget>[
        if (stars != null) ...<Widget>[
          AppStarRating.single(
            key: ValueKey<String>('history-record-rating-${record.resultId}'),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
        Expanded(
          child: Text.rich(
            TextSpan(
              children: <InlineSpan>[
                if (stars != null)
                  TextSpan(
                    text: stars,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                TextSpan(text: stars == null ? facts : ' · $facts'),
              ],
            ),
            semanticsLabel: stars == null ? null : '별점 $stars · $facts',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.historyRecordMeta.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
