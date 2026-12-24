import 'package:flutter/material.dart';

import '../../../../core/errors/error_report.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_button.dart';
import '../../../../widgets/app_snack_bar.dart';
import '../../../../widgets/app_state_view.dart';
import '../../../../widgets/app_switch.dart';
import '../../../profile/data/ad_consent_notice.dart';
import '../../../profile/data/marketing_consent_gateway.dart';
import '../../data/notification_access.dart';
import '../../data/notification_prompt_memory.dart';

/// The one settings switch for notifications. The only ones sent are
/// advertising ones, to members who agreed to them, so the switch shows the
/// agreement. Turning it on asks the phone first and saves the agreement
/// only once the phone allows notifications; turning it off withdraws the
/// agreement at once, whatever the phone says, so a withdrawal is never
/// harder than the agreement was. While the phone does not show them, a
/// line under the switch says so and offers the way to turn them on, and
/// the state is read again when the member comes back to the app. Without
/// [access] (the web) it is the agreement alone.
class NotificationSettingRow extends StatefulWidget {
  const NotificationSettingRow({
    this.access,
    this.consent,
    this.memory,
    this.isActive = true,
    this.now = DateTime.now,
    super.key,
  });

  final NotificationAccess? access;
  final MarketingConsentGateway? consent;
  final NotificationPromptMemory? memory;
  final bool isActive;
  final DateTime Function() now;

  @override
  State<NotificationSettingRow> createState() => _NotificationSettingRowState();
}

class _NotificationSettingRowState extends State<NotificationSettingRow>
    with WidgetsBindingObserver {
  /// `null` while it is read; always [NotificationStatus.on] without a phone.
  NotificationStatus? _phone;
  bool? _agreed;
  bool _busy = false;
  bool _failed = false;
  int _request = 0;

  /// The switch is being turned. Turning on may show the phone's permission
  /// prompt, which takes the app out and back; the reload that return
  /// brings would overrule the answer still on its way.
  bool _toggling = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.isActive) _load();
  }

  @override
  void didUpdateWidget(NotificationSettingRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.access != oldWidget.access ||
        widget.consent != oldWidget.consent ||
        widget.isActive != oldWidget.isActive) {
      _request++;
      _phone = null;
      _agreed = null;
      _busy = false;
      if (widget.isActive) _load();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.isActive && !_toggling) {
      _load();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final consent = widget.consent;
      if (consent == null) throw StateError('unavailable');
      final access = widget.access;
      final (phone, agreed) = await (
        access == null ? Future.value(NotificationStatus.on) : access.load(),
        consent.load(),
      ).wait;
      if (mounted && request == _request) {
        setState(() {
          _phone = phone;
          _agreed = agreed;
        });
      }
    } catch (_) {
      if (mounted && request == _request) setState(() => _failed = true);
    } finally {
      if (mounted && request == _request) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(bool on) =>
      _run((request) => on ? _turnOn(request) : _turnOff(request));

  /// Runs one change and tells what it answers: what to say, and whether
  /// it went well.
  Future<void> _run(
    Future<(String, bool)?> Function(int request) change,
  ) async {
    if (_busy || widget.consent == null) return;
    final request = ++_request;
    _toggling = true;
    setState(() => _busy = true);
    try {
      final told = await change(request);
      if (told != null && mounted && request == _request) {
        showAppSnackBar(context, told.$1, success: told.$2);
      }
    } finally {
      _toggling = false;
      if (mounted && request == _request) setState(() => _busy = false);
    }
  }

  void _set(int request, {NotificationStatus? phone, bool? agreed}) {
    if (!mounted || request != _request) return;
    setState(() {
      if (phone != null) _phone = phone;
      if (agreed != null) _agreed = agreed;
    });
  }

  /// The phone first, then the agreement: it is saved only once the phone
  /// allowed notifications. What to tell, and whether it went well.
  Future<(String, bool)?> _turnOn(int request) async {
    final access = widget.access;
    if (access != null) {
      final NotificationStatus phone;
      try {
        phone = await access.turnOn();
      } catch (error) {
        return (failureLine(error, '알림을 켜지 못했어요. 잠시 후 다시 시도해 주세요.'), false);
      }
      _set(request, phone: phone);
      // Refused by the phone: the row offers its settings.
      if (phone != NotificationStatus.on) return null;
    }
    try {
      final saved = await widget.consent!.save(true);
      if (!saved) throw StateError('unexpected_consent');
    } catch (error) {
      return (
        failureLine(
          error,
          access == null
              ? '설정을 저장하지 못했어요. 잠시 후 다시 시도해 주세요.'
              : '알림은 켰지만 수신 동의를 저장하지 못했어요. 잠시 후 다시 시도해 주세요.',
        ),
        false,
      );
    }
    _set(request, agreed: true);
    final notice = adConsentNotice(accepted: true, on: widget.now());
    return (access == null ? notice : '알림을 켰어요. $notice', true);
  }

  /// Agreed already, but this phone does not show notifications yet: only
  /// the phone is turned on.
  Future<(String, bool)?> _turnPhoneOn(int request) async {
    final NotificationStatus phone;
    try {
      phone = await widget.access!.turnOn();
    } catch (error) {
      return (failureLine(error, '알림을 켜지 못했어요. 잠시 후 다시 시도해 주세요.'), false);
    }
    _set(request, phone: phone);
    // Refused by the phone: the line offers its settings.
    if (phone != NotificationStatus.on) return null;
    return ('알림을 켰어요.', true);
  }

  /// The agreement first: once it is withdrawn nothing is sent, whatever
  /// becomes of the phone.
  Future<(String, bool)?> _turnOff(int request) async {
    try {
      final saved = await widget.consent!.save(false);
      if (saved) throw StateError('unexpected_consent');
    } catch (error) {
      return (failureLine(error, '설정을 저장하지 못했어요. 잠시 후 다시 시도해 주세요.'), false);
    }
    _set(request, agreed: false);
    final notice = adConsentNotice(accepted: false, on: widget.now());
    final access = widget.access;
    if (access == null) return (notice, true);
    try {
      _set(request, phone: await access.turnOff());
      await widget.memory?.stopAsking();
    } catch (error, stack) {
      reportError(error, stack, where: 'notification setting');
    }
    return ('알림을 껐어요. $notice', true);
  }

  Widget _control() {
    if (_failed) return AppRetryButton(onPressed: _load);
    final agreed = _agreed;
    if (_phone == null || agreed == null) return const AppSmallSpinner();
    return AppSwitch(
      key: const ValueKey<String>('notification-switch'),
      value: agreed,
      onChanged: _busy || !widget.isActive ? null : _toggle,
      semanticLabel: '알림 받기',
    );
  }

  /// The line under the switch while this phone does not show
  /// notifications, with the way to turn them on; `null` while they show or
  /// nothing is waiting for them.
  Widget? _phoneLine() {
    final agreed = _agreed;
    if (_failed || agreed == null) return null;
    final (String, Widget)? line = switch (_phone) {
      NotificationStatus.blocked => (
        agreed ? '기기 알림이 꺼져 있어 알림이 오지 않아요.' : '폰 설정에서 술결 알림이 꺼져 있어요',
        _lineButton(
          key: 'notification-open-settings',
          label: '설정 열기',
          onPressed: widget.access!.openPhoneSettings,
        ),
      ),
      NotificationStatus.off when agreed => (
        '기기 알림이 꺼져 있어 알림이 오지 않아요.',
        _lineButton(
          key: 'notification-turn-on-phone',
          label: '알림 켜기',
          onPressed: _busy || !widget.isActive
              ? null
              : () => _run(_turnPhoneOn),
        ),
      ),
      _ => null,
    };
    if (line == null) return null;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s10),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(line.$1, style: AppTextStyles.caption)),
          const SizedBox(width: AppSpacing.md),
          line.$2,
        ],
      ),
    );
  }

  Widget _lineButton({
    required String key,
    required String label,
    required VoidCallback? onPressed,
  }) => AppButton(
    key: ValueKey<String>(key),
    label: label,
    size: AppButtonSize.compact,
    variant: AppButtonVariant.secondary,
    widthMode: AppButtonWidthMode.intrinsic,
    onPressed: onPressed,
  );

  @override
  Widget build(BuildContext context) {
    final phoneLine = _phoneLine();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.menuRowHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.s10),
            child: Row(
              children: <Widget>[
                const Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('알림 받기', style: AppTextStyles.feedBottleName),
                      SizedBox(height: AppSpacing.xxs),
                      Text(
                        '새 소식과 혜택을 알려 드려요',
                        style: AppTextStyles.drinkListFacts,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                _control(),
              ],
            ),
          ),
        ),
        ?phoneLine,
      ],
    );
  }
}
