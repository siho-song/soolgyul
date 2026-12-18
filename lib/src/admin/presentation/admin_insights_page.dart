import 'dart:async';

import 'package:flutter/material.dart';

import '../../design/app_tokens.dart';
import '../../design/app_typography.dart';
import '../admin_editorial_models.dart';
import '../data/admin_editorial_gateway.dart';
import 'admin_widgets.dart';

/// What members do, as the server counted it: every screen, table, label
/// and note comes from the server, and this page only draws them for the
/// period the admin picks.
class AdminInsightsPage extends StatefulWidget {
  const AdminInsightsPage({required this.gateway, super.key});

  final AdminEditorialGateway gateway;

  @override
  State<AdminInsightsPage> createState() => _AdminInsightsPageState();
}

class _AdminInsightsPageState extends State<AdminInsightsPage> {
  /// Days back, or null for all time.
  int? _days = 30;
  AdminInsights? _insights;
  bool _failed = false;

  /// Google Analytics' screen, loaded beside the server's: when GA cannot
  /// be read, the rest of the page still shows.
  AdminInsightSection? _ga;
  bool _gaFailed = false;

  /// Counts which load is the newest, so a slow answer for a period the
  /// admin has already left is dropped.
  int _load = 0;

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
        else ...<Widget>[
          for (final section in insights.sections)
            _Section(key: ValueKey<String>(section.key), section: section),
          if (_ga case final ga?)
            _Section(key: ValueKey<String>(ga.key), section: ga)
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
        ],
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.section, super.key});

  final AdminInsightSection section;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(section.title, style: AppTextStyles.sectionTitle),
        if (section.note case final note?) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Text(note, style: AppTextStyles.caption),
        ],
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.lg,
          runSpacing: AppSpacing.lg,
          children: <Widget>[
            for (final table in section.tables)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: AdminSection(
                  key: ValueKey<String>('${section.key}-${table.key}'),
                  title: table.title,
                  description: table.note,
                  child: _Table(table: table),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class _Table extends StatelessWidget {
  const _Table({required this.table});

  final AdminInsightTable table;

  @override
  Widget build(BuildContext context) {
    if (table.rows.isEmpty) {
      return Text('아직 없어요.', style: AppTextStyles.bodyMuted);
    }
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
                for (final cell in row.cells)
                  _Padded(
                    Text(
                      insightCellLabel(cell),
                      style: AppTextStyles.body,
                      textAlign: TextAlign.end,
                    ),
                  ),
              ],
            ),
        ],
      ),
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
      vertical: AppSpacing.xs,
    ),
    child: child,
  );
}

/// A cell as the page shows it: `5/12 (42%)` for a part of a whole, the
/// number alone otherwise, and a dash for what cannot be counted yet.
String insightCellLabel(AdminInsightCell cell) {
  final value = cell.value;
  if (value == null) return '—';
  final number = value == value.roundToDouble()
      ? value.round().toString()
      : value.toStringAsFixed(1);
  final of = cell.of;
  if (of == null) return number;
  if (of == 0) return '$number/0';
  return '$number/$of (${(value * 100 / of).round()}%)';
}
