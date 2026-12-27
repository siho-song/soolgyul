import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../design/app_tokens.dart';
import '../../design/app_typography.dart';
import '../admin_editorial_models.dart';
import '../data/admin_editorial_gateway.dart';
import 'admin_widgets.dart';
import 'admin_ad_comparison.dart';

/// What members do, as the server counted it: every screen, table, label
/// and note comes from the server, which also says how each table is drawn.
/// This page shows one screen at a time, for the period the admin picks.
class AdminInsightsPage extends StatefulWidget {
  const AdminInsightsPage({required this.gateway, super.key});

  final AdminEditorialGateway gateway;

  @override
  State<AdminInsightsPage> createState() => _AdminInsightsPageState();
}

/// The GA screen's tab, named before its numbers arrive.
const _gaKey = 'ga';
const _gaTabLabel = '앱·웹 방문 (GA)';

class _AdminInsightsPageState extends State<AdminInsightsPage> {
  /// Days back, or null for all time.
  int? _days = 30;
  AdminInsights? _insights;
  bool _failed = false;

  /// Google Analytics' screen, loaded beside the server's: when GA cannot
  /// be read, the rest of the page still shows.
  AdminInsightSection? _ga;
  bool _gaFailed = false;

  /// The screen shown, by key; the first one until the admin picks another.
  String? _tab;

  /// Counts which load is the newest, so a slow answer for a period the
  /// admin has already left is dropped.
  int _load = 0;
  final _adEntries = <int?, Map<String, String>>{};

  @override
  void initState() {
    super.initState();
    unawaited(_fetch());
  }

  Future<void> _fetch() async {
    final load = ++_load;
    setState(() {
      _failed = false;
      _insights = null;
      _ga = null;
      _gaFailed = false;
    });
    unawaited(_fetchGa(load));
    try {
      final insights = await widget.gateway.loadInsights(days: _days);
      if (mounted && load == _load) setState(() => _insights = insights);
    } catch (_) {
      if (mounted && load == _load) setState(() => _failed = true);
    }
  }

  Future<void> _fetchGa(int load) async {
    try {
      final ga = await widget.gateway.loadGaInsights(days: _days);
      if (mounted && load == _load) setState(() => _ga = ga);
    } catch (_) {
      if (mounted && load == _load) setState(() => _gaFailed = true);
    }
  }

  void _retryGa() {
    setState(() => _gaFailed = false);
    unawaited(_fetchGa(_load));
  }

  void _pick(int? days) {
    if (days == _days) return;
    _days = days;
    unawaited(_fetch());
  }

  @override
  Widget build(BuildContext context) {
    final insights = _insights;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      children: <Widget>[
        Text('데이터', style: AppTextStyles.screenTitle),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '회원이 앱에서 한 일을 서버가 센 숫자예요. 관리자·직원 계정과 탈퇴 중인 계정은 빼고 셉니다.',
          style: AppTextStyles.caption,
        ),
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            SegmentedButton<int?>(
              key: const ValueKey<String>('admin-insights-period'),
              segments: const <ButtonSegment<int?>>[
                ButtonSegment<int?>(value: 7, label: Text('최근 7일')),
                ButtonSegment<int?>(value: 30, label: Text('최근 30일')),
                ButtonSegment<int?>(value: null, label: Text('전체')),
              ],
              selected: <int?>{_days},
              showSelectedIcon: false,
              onSelectionChanged: (picked) => _pick(picked.single),
            ),
            if (insights != null)
              TextButton.icon(
                onPressed: _fetch,
                icon: const Icon(Icons.refresh),
                label: const Text('새로고침'),
              ),
            if (insights != null)
              Text(
                '${adminTimeLabel(insights.generatedAt)} 기준',
                style: AppTextStyles.caption,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),
        if (_failed)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('불러오지 못했습니다.', style: AppTextStyles.body),
              TextButton(onPressed: _fetch, child: const Text('다시 시도')),
            ],
          )
        else if (insights == null)
          const Padding(
            padding: EdgeInsets.all(AppSpacing.xxl),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          ..._screens(insights.sections),
      ],
    );
  }

  List<Widget> _screens(List<AdminInsightSection> sections) {
    final tabs = <(String, String)>[
      for (final section in sections) (section.key, section.title),
      (_gaKey, _ga?.title ?? _gaTabLabel),
    ];
    final shown = tabs.any((tab) => tab.$1 == _tab) ? _tab! : tabs.first.$1;
    final section = shown == _gaKey
        ? _ga
        : sections.firstWhere((section) => section.key == shown);
    return <Widget>[
      _Tabs(
        tabs: tabs,
        shown: shown,
        onPick: (key) => setState(() => _tab = key),
      ),
      const SizedBox(height: AppSpacing.xl),
      if (shown == 'acquisition') ...[
        AdminAdComparison(
          key: ValueKey(_days),
          entries: _adEntries.putIfAbsent(_days, () => {}),
        ),
        const SizedBox(height: AppSpacing.lg),
      ],
      if (section != null)
        _Screen(key: ValueKey<String>(section.key), section: section)
      else if (_gaFailed)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('GA 숫자를 불러오지 못했습니다.', style: AppTextStyles.body),
            TextButton(onPressed: _retryGa, child: const Text('다시 시도')),
          ],
        )
      else
        Text('GA 숫자를 불러오는 중이에요.', style: AppTextStyles.caption),
    ];
  }
}

/// The screens as a row of tabs, the shown one underlined.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.tabs, required this.shown, required this.onPick});

  final List<(String, String)> tabs;
  final String shown;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
    ),
    child: Wrap(
      children: <Widget>[
        for (final (key, title) in tabs)
          InkWell(
            key: ValueKey<String>('admin-insights-tab-$key'),
            onTap: () => onPick(key),
            child: Container(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md - 2,
              ),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: key == shown
                        ? AppColors.actionPrimary
                        : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: Text(
                title,
                style: AppTextStyles.body.copyWith(
                  fontWeight: key == shown ? FontWeight.w700 : FontWeight.w500,
                  color: key == shown
                      ? AppColors.textPrimary
                      : AppColors.textTertiary,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// One screen: what it answers, then its tables. Tiles and the weekly chart
/// take the whole width; bars and tables sit two to a row when there is room.
class _Screen extends StatelessWidget {
  const _Screen({required this.section, super.key});

  final AdminInsightSection section;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      if (section.note case final note?) ...<Widget>[
        Text(
          note,
          style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.lg),
      ],
      LayoutBuilder(
        builder: (context, constraints) {
          final full = math.min(constraints.maxWidth, 1160.0);
          final half = full >= 760 ? (full - AppSpacing.lg) / 2 : full;
          return Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.lg,
            children: <Widget>[
              for (final table in section.tables)
                SizedBox(
                  width: switch (table.form) {
                    _ when table.columns.length >= 4 => full,
                    AdminInsightForm.tiles || AdminInsightForm.chart => full,
                    _ => half,
                  },
                  child: AdminSection(
                    key: ValueKey<String>('${section.key}-${table.key}'),
                    title: table.title,
                    description: table.note,
                    trailing: table.period == null
                        ? null
                        : _PeriodBadge(table.period!),
                    child: _TableBody(table: table),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}

/// The time a table's numbers cover, beside its title.
class _PeriodBadge extends StatelessWidget {
  const _PeriodBadge(this.period);

  final String period;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(left: AppSpacing.md),
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 3),
    decoration: BoxDecoration(
      color: AppColors.surfaceMuted,
      borderRadius: BorderRadius.circular(AppRadii.chip),
    ),
    child: Text(
      period,
      style: AppTextStyles.caption.copyWith(
        color: AppColors.textSecondary,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _TableBody extends StatelessWidget {
  const _TableBody({required this.table});

  final AdminInsightTable table;

  @override
  Widget build(BuildContext context) {
    if (table.rows.isEmpty) {
      return Text('아직 없어요.', style: AppTextStyles.bodyMuted);
    }
    return switch (table.form) {
      AdminInsightForm.tiles => _Tiles(table: table),
      AdminInsightForm.bars => _Bars(table: table),
      AdminInsightForm.chart => _WeeklyCharts(table: table),
      _ => _Table(table: table),
    };
  }
}

/// One big number a row, with what it is and how it compares: all in one
/// line when they fit at 150 wide or more.
class _Tiles extends StatelessWidget {
  const _Tiles({required this.table});

  final AdminInsightTable table;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = AppSpacing.md;
      final fit = ((constraints.maxWidth + gap) / (150 + gap)).floor();
      final perRow = math.max(1, math.min(table.rows.length, fit));
      final width = (constraints.maxWidth - gap * (perRow - 1)) / perRow;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: <Widget>[for (final row in table.rows) _tile(row, width)],
      );
    },
  );

  Widget _tile(AdminInsightRow row, double width) => Container(
    width: width,
    padding: const EdgeInsets.all(AppSpacing.lg),
    decoration: BoxDecoration(
      color: AppColors.surfaceSoft,
      borderRadius: BorderRadius.circular(AppRadii.compactCard),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          row.label,
          style: AppTextStyles.caption.copyWith(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        _TileNumber(cell: row.cells.first, unit: table.unit),
        if (row.note case final note?) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Text(note, style: AppTextStyles.caption),
        ],
      ],
    ),
  );
}

class _TileNumber extends StatelessWidget {
  const _TileNumber({required this.cell, required this.unit});

  final AdminInsightCell cell;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    final value = cell.value;
    final of = cell.of;
    return Text.rich(
      TextSpan(
        children: <InlineSpan>[
          TextSpan(
            text: value == null ? '—' : insightNumber(value),
            style: const TextStyle(
              fontFamily: AppFonts.display,
              fontSize: 30,
              height: 1.2,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          if (value != null && of != null)
            TextSpan(
              text: ' / ${insightNumber(of)}${unit ?? ''}',
              style: AppTextStyles.body.copyWith(color: AppColors.textTertiary),
            )
          else if (value != null && unit != null)
            TextSpan(
              text: unit,
              style: AppTextStyles.body.copyWith(color: AppColors.textTertiary),
            ),
        ],
      ),
    );
  }
}

/// A bar a row for its first cell: its share of its whole, or of the
/// largest row when it is a count of its own.
class _Bars extends StatelessWidget {
  const _Bars({required this.table});

  final AdminInsightTable table;

  @override
  Widget build(BuildContext context) {
    final largest = table.rows
        .map((row) => row.cells.first.value ?? 0)
        .fold<num>(0, math.max);
    return Column(
      children: <Widget>[
        for (final row in table.rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs + 2),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 180,
                  child: Text(
                    row.label,
                    style: AppTextStyles.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: _Bar(fraction: _fraction(row.cells.first, largest)),
                ),
                const SizedBox(width: AppSpacing.md),
                SizedBox(
                  width: 118,
                  child: _BarValue(cell: row.cells.first, unit: table.unit),
                ),
              ],
            ),
          ),
      ],
    );
  }

  static double _fraction(AdminInsightCell cell, num largest) {
    final value = cell.value ?? 0;
    final whole = cell.of ?? largest;
    return whole <= 0 ? 0 : (value / whole).clamp(0, 1).toDouble();
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.fraction});

  final double fraction;

  @override
  Widget build(BuildContext context) => Container(
    height: 12,
    decoration: BoxDecoration(
      color: AppColors.surfaceMuted,
      borderRadius: BorderRadius.circular(4),
    ),
    alignment: Alignment.centerLeft,
    child: FractionallySizedBox(
      widthFactor: fraction,
      heightFactor: 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.actionPrimary,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    ),
  );
}

/// A bar's number: `33%` over `3명 중 1명` for a share, the count alone
/// otherwise, a dash when there is nothing to count.
class _BarValue extends StatelessWidget {
  const _BarValue({required this.cell, required this.unit});

  final AdminInsightCell cell;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    final strong = AppTextStyles.body.copyWith(fontWeight: FontWeight.w700);
    final value = cell.value;
    final of = cell.of;
    if (value == null) {
      return Text('—', style: strong, textAlign: TextAlign.end);
    }
    if (of == null) {
      return Text(
        '${insightNumber(value)}${unit ?? ''}',
        style: strong,
        textAlign: TextAlign.end,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Text(insightShare(cell), style: strong),
        Text(insightPartOf(cell, unit), style: AppTextStyles.caption),
      ],
    );
  }
}

/// A bar chart a column, the weeks in the server's order (oldest first).
/// The latest week and the largest one carry their number; every bar tells
/// its own when pointed at.
class _WeeklyCharts extends StatelessWidget {
  const _WeeklyCharts({required this.table});

  final AdminInsightTable table;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final perRow = constraints.maxWidth >= 900
          ? 4
          : constraints.maxWidth >= 480
          ? 2
          : 1;
      const gap = AppSpacing.xl;
      final width = (constraints.maxWidth - gap * (perRow - 1)) / perRow;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: <Widget>[
          for (var column = 0; column < table.columns.length; column++)
            SizedBox(
              width: width,
              child: _WeeklyChart(
                title: table.columns[column],
                weeks: <(String, num)>[
                  for (final row in table.rows)
                    (row.label, row.cells[column].value ?? 0),
                ],
              ),
            ),
        ],
      );
    },
  );
}

class _WeeklyChart extends StatelessWidget {
  const _WeeklyChart({required this.title, required this.weeks});

  final String title;
  final List<(String, num)> weeks;

  @override
  Widget build(BuildContext context) {
    final largest = weeks.map((week) => week.$2).fold<num>(0, math.max);
    final largestAt = weeks.indexWhere((week) => week.$2 == largest);
    const chartHeight = 112.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          title,
          style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          height: chartHeight + 18,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              for (var at = 0; at < weeks.length; at++)
                Expanded(
                  child: Tooltip(
                    message:
                        '${weeks[at].$1} 주 · ${insightNumber(weeks[at].$2)}',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1.5),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: <Widget>[
                          if (largest > 0 &&
                              (at == weeks.length - 1 || at == largestAt))
                            Text(
                              insightNumber(weeks[at].$2),
                              style: AppTextStyles.caption.copyWith(
                                fontSize: 11,
                                color: AppColors.textSecondary,
                              ),
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.visible,
                            ),
                          Container(
                            height: largest <= 0
                                ? 0
                                : math.max(
                                    weeks[at].$2 > 0 ? 3.0 : 0.0,
                                    chartHeight * weeks[at].$2 / largest,
                                  ),
                            decoration: const BoxDecoration(
                              color: AppColors.actionPrimary,
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1, color: AppColors.borderSubtle),
        const SizedBox(height: AppSpacing.xs),
        if (weeks.isNotEmpty)
          Row(
            children: <Widget>[
              Text(weeks.first.$1, style: AppTextStyles.caption),
              const Spacer(),
              Text(weeks.last.$1, style: AppTextStyles.caption),
            ],
          ),
      ],
    );
  }
}

/// A table; a share reads `33%` over `1/3`.
class _Table extends StatelessWidget {
  const _Table({required this.table});

  final AdminInsightTable table;

  @override
  Widget build(BuildContext context) {
    final header = AppTextStyles.caption.copyWith(fontWeight: FontWeight.w700);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: <TableRow>[
          TableRow(
            children: <Widget>[
              const SizedBox.shrink(),
              for (final column in table.columns)
                _Padded(Text(column, style: header, textAlign: TextAlign.end)),
            ],
          ),
          for (final row in table.rows)
            TableRow(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.borderSubtle)),
              ),
              children: <Widget>[
                _Padded(Text(row.label, style: AppTextStyles.body)),
                for (final cell in row.cells) _Padded(_TableCell(cell: cell)),
              ],
            ),
        ],
      ),
    );
  }
}

class _TableCell extends StatelessWidget {
  const _TableCell({required this.cell});

  final AdminInsightCell cell;

  @override
  Widget build(BuildContext context) {
    final value = cell.value;
    final of = cell.of;
    if (value == null || of == null || of == 0) {
      return Text(
        value == null || of == 0 ? '—' : insightNumber(value),
        style: AppTextStyles.body,
        textAlign: TextAlign.end,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Text(
          insightShare(cell),
          style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700),
        ),
        Text(
          '${insightNumber(value)}/${insightNumber(of)}',
          style: AppTextStyles.caption,
        ),
      ],
    );
  }
}

class _Padded extends StatelessWidget {
  const _Padded(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.sm,
      vertical: AppSpacing.xs + 2,
    ),
    child: child,
  );
}

/// A part of a whole as a percentage; a dash when the whole is nothing.
String insightShare(AdminInsightCell cell) {
  final value = cell.value;
  final of = cell.of;
  if (value == null || of == null || of == 0) return '—';
  return '${(value * 100 / of).round()}%';
}

/// A part of a whole in words: `3명 중 1명`, or `대상 없음` when there is
/// nobody to count yet.
String insightPartOf(AdminInsightCell cell, String? unit) {
  final value = cell.value;
  final of = cell.of;
  if (value == null || of == null) return '';
  if (of == 0) return '대상 없음';
  final word = unit ?? '';
  return '${insightNumber(of)}$word 중 ${insightNumber(value)}$word';
}
