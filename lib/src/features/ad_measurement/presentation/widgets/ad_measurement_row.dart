import 'dart:async';

import 'package:app_settings/app_settings.dart';
import 'package:flutter/material.dart';

import '../../../../design/app_typography.dart';
import '../../../../widgets/app_list_row.dart';
import '../../data/ad_measurement.dart';
import 'ad_consent_dialog.dart';

/// 「광고 성과 측정」 in 약관 및 정책: this phone's answer, and where to
/// change it. Android asks the app's sheet again; an iPhone opens the
/// phone's settings, where the system's answer lives, or puts the system's
/// question first on a phone never asked (a member who joined before ads
/// were measured), whose settings have no such switch yet.
class AdMeasurementRow extends StatefulWidget {
  const AdMeasurementRow({
    required this.measurement,
    required this.openPrivacy,
    super.key,
  });

  final AdMeasurement measurement;

  /// Opens the privacy policy, linked from the sheet.
  final VoidCallback openPrivacy;

  @override
  State<AdMeasurementRow> createState() => _AdMeasurementRowState();
}

class _AdMeasurementRowState extends State<AdMeasurementRow>
    with WidgetsBindingObserver {
  AdConsent? _consent;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_read());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from the phone's settings, the answer may have changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_read());
  }

  Future<void> _read() async {
    final consent = await widget.measurement.consent();
    if (mounted) setState(() => _consent = consent);
  }

  Future<void> _change() async {
    final measurement = widget.measurement;
    if (!measurement.asksInApp) {
      if (await measurement.consent() == AdConsent.unasked) {
        await measurement.askSystem();
        await _read();
      } else {
        await AppSettings.openAppSettings();
      }
      return;
    }
    final agreed = await askAdConsent(context, openPrivacy: widget.openPrivacy);
    if (agreed == null) return;
    await measurement.answer(agreed: agreed);
    await _read();
  }

  @override
  Widget build(BuildContext context) {
    final consent = _consent;
    return AppListRow(
      key: const ValueKey<String>('policy-ad-measurement'),
      title: '광고 성과 측정 (Meta)',
      subtitle: widget.measurement.asksInApp ? null : '설정 → 술결 → 추적 허용에서 바꿔요',
      trailing: consent == null
          ? null
          : Text(switch (consent) {
              AdConsent.agreed => '동의함',
              AdConsent.refused => '동의 안 함',
              AdConsent.unasked => '묻기 전',
            }, style: AppTextStyles.bodyMuted),
      onPressed: _change,
      density: AppListRowDensity.compact,
      inset: AppListRowInset.none,
      showDivider: false,
    );
  }
}
