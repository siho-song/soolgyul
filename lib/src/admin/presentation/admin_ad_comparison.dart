import 'package:flutter/material.dart';

import '../../design/app_tokens.dart';
import '../../design/app_typography.dart';
import 'admin_widgets.dart';

/// Manual figures stay on the open data page, separate from linked accounts.
class AdminAdComparison extends StatefulWidget {
  const AdminAdComparison({required this.entries, super.key});

  final Map<String, String> entries;

  @override
  State<AdminAdComparison> createState() => _AdminAdComparisonState();
}

class _AdminAdComparisonState extends State<AdminAdComparison> {
  static const channels = ['Apple Ads', '메타 앱 광고', '메타 웹 광고'];
  static const metrics = ['지출액(원)', '클릭', '설치', '가입', '첫 기록'];
  static final amount = RegExp(r'^(?:[0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)$');

  int? _value(String key) {
    final text = widget.entries[key]?.trim() ?? '';
    if (!amount.hasMatch(text)) return null;
    final digits = text.replaceAll(',', '');
    return digits.length > 12 ? null : int.tryParse(digits);
  }

  String _cost(String channel, String metric) {
    final spend = _value('$channel-지출액(원)');
    final count = _value('$channel-$metric');
    if (spend == null || count == null || count == 0) return '—';
    return '${insightNumber((spend / count).round())}원';
  }

  Widget _input(String channel, String metric) {
    final key = '$channel-$metric';
    final invalid =
        (widget.entries[key]?.trim().isNotEmpty ?? false) &&
        _value(key) == null;
    return SizedBox(
      width: 116,
      child: TextFormField(
        key: ValueKey(key),
        initialValue: widget.entries[key],
        keyboardType: TextInputType.number,
        textAlign: TextAlign.right,
        style: AppTextStyles.body,
        decoration: InputDecoration(
          isDense: true,
          labelText: metric,
          hintText: '—',
          border: const OutlineInputBorder(),
          errorText: invalid ? '정수로 입력' : null,
        ),
        onChanged: (value) => setState(() => widget.entries[key] = value),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AdminSection(
    title: '광고별 비용 비교 · 직접 입력',
    description:
        '같은 기간의 광고 보고서 수치를 입력해 주세요. 가입과 첫 기록은 실제로 완료한 사람 수를 넣고, 모르는 값은 비워 두세요. 이 화면을 나가면 입력값이 사라져요.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final channel in channels) ...[
          if (channel != channels.first) const Divider(height: 32),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 116,
                child: Text(channel, style: AppTextStyles.cardTitle),
              ),
              for (final metric in metrics) _input(channel, metric),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xl,
            runSpacing: AppSpacing.xs,
            children: [
              for (final metric in metrics.skip(1))
                Text(
                  '$metric당 ${_cost(channel, metric)}',
                  style: AppTextStyles.body,
                ),
            ],
          ),
        ],
      ],
    ),
  );
}
