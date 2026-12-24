import 'package:flutter/material.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../data/preference_history_content.dart';
import 'history_kind_picture.dart';

/// The month as round days with no grid lines: a recorded day shows the
/// bottle of its first record's kind, and how many more there are.
class HistoryCalendar extends StatelessWidget {
  const HistoryCalendar({
    super.key,
    required this.days,
    required this.today,
    this.onSelectDay,
  });

  final List<HistoryDay> days;
  final DateTime today;

  /// Called with the tapped day of the shown month.
  final ValueChanged<DateTime>? onSelectDay;

  @override
  Widget build(BuildContext context) => Column(
    children: <Widget>[
      const Row(
        children: <Widget>[
          _WeekLabel('일', color: AppColors.statusError),
          _WeekLabel('월'),
          _WeekLabel('화'),
          _WeekLabel('수'),
          _WeekLabel('목'),
          _WeekLabel('금'),
          _WeekLabel('토', color: AppDataColors.sake),
        ],
      ),
      const SizedBox(height: AppSpacing.sm),
      GridView.builder(
        key: const ValueKey<String>('history-calendar-grid'),
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: days.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 7,
          mainAxisExtent: _HistoryDayMarker.height,
          mainAxisSpacing: AppSpacing.xs,
        ),
        itemBuilder: (context, index) {
          final cell = days[index];
          final date = cell.date;
          final select = onSelectDay;
          final marker = _HistoryDayMarker(
            day: cell,
            today: date != null && historySameDay(date, today),
          );
          if (date == null || select == null) return marker;
          return Semantics(
            button: true,
            selected: cell.selected,
            label: cell.spokenLabel,
            // The cell is read as its label alone, not also as the bare
            // day number drawn inside it.
            excludeSemantics: true,
            onTap: () => select(date),
            child: GestureDetector(
              key: ValueKey<String>('history-day-${date.day}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => select(date),
              child: marker,
            ),
          );
        },
      ),
    ],
  );
}

class _WeekLabel extends StatelessWidget {
  const _WeekLabel(this.text, {this.color = AppColors.textWarmTertiary});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Text(
      text,
      textAlign: TextAlign.center,
      textScaler: TextScaler.noScaling,
      style: AppTextStyles.labelSmall.copyWith(color: color),
    ),
  );
}

/// One day: its circle over its number. The picked day has a brown ring;
/// today only a bold brown number, so the two are not mixed up.
class _HistoryDayMarker extends StatelessWidget {
  const _HistoryDayMarker({required this.day, required this.today});

  final HistoryDay day;
  final bool today;

  static const _circle = 36.0;

  /// The circle, the gap and the number's line.
  static const height = 56.0;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: day.muted ? .35 : 1,
    child: Column(
      children: <Widget>[
        Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Container(
              key: day.selected
                  ? const ValueKey<String>('history-selected-day')
                  : null,
              width: _circle,
              height: _circle,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: historyKindSurface(day.firstType),
              ),
              foregroundDecoration: day.selected
                  ? BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.actionPrimary,
                        width: 2,
                      ),
                    )
                  : null,
              child: day.kinds.isEmpty
                  ? null
                  : HistoryKindPicture(type: day.firstType, size: 22),
            ),
            if (day.kinds.length > 1)
              Positioned(
                right: -AppSpacing.s6,
                bottom: -AppSpacing.xxs,
                child: _MoreBadge(day.kinds.length - 1),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          day.text,
          textScaler: TextScaler.noScaling,
          style: today || day.selected
              ? AppTextStyles.historyCalendarDay.copyWith(
                  color: AppColors.actionPrimary,
                  fontWeight: FontWeight.w800,
                )
              : AppTextStyles.historyCalendarDay,
        ),
      ],
    ),
  );
}

/// How many bottles the day has besides the one drawn.
class _MoreBadge extends StatelessWidget {
  const _MoreBadge(this.count);

  final int count;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.xs,
      vertical: AppSpacing.xxs,
    ),
    decoration: BoxDecoration(
      color: AppColors.actionPrimary,
      borderRadius: BorderRadius.circular(AppRadii.pill),
      border: Border.all(
        color: AppColors.surfaceCard,
        width: 1.5,
        strokeAlign: BorderSide.strokeAlignOutside,
      ),
    ),
    child: Text(
      '+$count',
      textScaler: TextScaler.noScaling,
      style: AppTextStyles.historyCalendarOverflow,
    ),
  );
}
