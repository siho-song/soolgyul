import 'package:flutter/material.dart';
import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/app_list_row.dart';
import '../../../widgets/app_surface.dart';
import '../../notifications/data/notification_access.dart';
import '../../notifications/data/notification_prompt_memory.dart';
import '../../notifications/presentation/widgets/notification_setting_row.dart';
import '../data/marketing_consent_gateway.dart';
import '../data/account_deletion_gateway.dart';
import 'legal_document_link.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_state_view.dart';
import '../../../core/errors/error_report.dart';
import '../../ad_measurement/data/ad_measurement.dart';
import '../../ad_measurement/presentation/widgets/ad_measurement_row.dart';

class PolicyScreen extends StatefulWidget {
  const PolicyScreen({
    required this.onSignOut,
    this.onRequestAccountDeletion,
    this.marketingConsentGateway,
    this.notificationAccess,
    this.notificationPromptMemory,
    this.adMeasurement,
    this.isActive = true,
    super.key,
  });

  final Future<void> Function() onSignOut;
  final Future<void> Function()? onRequestAccountDeletion;
  final MarketingConsentGateway? marketingConsentGateway;

  /// `null` (the web) leaves 「알림 받기」 the advertising agreement alone.
  final NotificationAccess? notificationAccess;
  final NotificationPromptMemory? notificationPromptMemory;

  /// `null` (the web, or a build that measures no ads) shows no row for it.
  final AdMeasurement? adMeasurement;
  final bool isActive;

  @override
  State<PolicyScreen> createState() => _PolicyScreenState();
}

class _PolicyScreenState extends State<PolicyScreen> {
  bool _signOutPending = false;
  bool _deletionPending = false;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.screenX,
      AppSpacing.sm,
      AppSpacing.screenX,
      AppSpacing.massive,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppSection(
          key: const ValueKey<String>('policy-documents-section'),
          child: Column(
            children: <Widget>[
              _PolicyDocumentRow(
                title: '서비스 이용약관',
                showDivider: true,
                onPressed: () =>
                    openLegalDocument(context, LegalDocument.terms),
              ),
              _PolicyDocumentRow(
                title: '개인정보 처리방침',
                onPressed: () =>
                    openLegalDocument(context, LegalDocument.privacy),
              ),
            ],
          ),
        ),
        const AppSectionRule(),
        const Text('알림 및 수신 설정', style: AppTextStyles.cardTitle),
        const SizedBox(height: AppSpacing.md),
        AppSection(
          key: const ValueKey<String>('policy-marketing-section'),
          child: NotificationSettingRow(
            access: widget.notificationAccess,
            consent: widget.marketingConsentGateway,
            memory: widget.notificationPromptMemory,
            isActive: widget.isActive,
          ),
        ),
        if (widget.adMeasurement case final measurement?) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          AppSection(
            key: const ValueKey<String>('policy-ad-measurement-section'),
            child: AdMeasurementRow(
              measurement: measurement,
              openPrivacy: () =>
                  openLegalDocument(context, LegalDocument.privacy),
            ),
          ),
        ],
        const AppSectionRule(),
        const Text('계정 관리', style: AppTextStyles.cardTitle),
        const SizedBox(height: AppSpacing.md),
        AppSection(
          key: const ValueKey<String>('policy-account-section'),
          child: Column(
            children: <Widget>[
              AppListRow(
                key: const ValueKey<String>('policy-sign-out'),
                title: '로그아웃',
                onPressed: _signOutPending || _deletionPending
                    ? null
                    : _confirmSignOut,
                // The row turns while the request is on its way.
                trailing: _signOutPending ? _busy('로그아웃하는 중') : null,
                density: AppListRowDensity.compact,
                inset: AppListRowInset.none,
                showDivider: true,
              ),
              AppListRow(
                key: const ValueKey<String>('policy-account-deletion'),
                title: '계정 삭제',
                onPressed: _deletionPending || _signOutPending
                    ? null
                    : _showAccountDeletion,
                trailing: _deletionPending ? _busy('계정 삭제를 요청하는 중') : null,
                density: AppListRowDensity.compact,
                inset: AppListRowInset.none,
                showDivider: false,
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _busy(String label) => AppSmallSpinner(semanticsLabel: label);

  Future<void> _confirmSignOut() async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (context) => AppDialogBody(
        title: '로그아웃 확인',
        body: '로그인 상태가 해제돼요.',
        actions: <Widget>[
          AppButton(
            label: '취소',
            variant: AppButtonVariant.neutral,
            size: AppButtonSize.popup,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          AppButton(
            key: const ValueKey<String>('policy-sign-out-confirm'),
            label: '로그아웃',
            size: AppButtonSize.popup,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }

    // The reader may leave this page while the request is on its way; a
    // failure is still told, on whatever page they are on.
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _signOutPending = true);
    try {
      await widget.onSignOut();
    } catch (error) {
      _tell(messenger, failureLine(error, '로그아웃하지 못했어요. 잠시 후 다시 시도해 주세요.'));
    } finally {
      if (mounted) {
        setState(() => _signOutPending = false);
      }
    }
  }

  /// Asks before the account is given up, as the sign-out does. 삭제 goes
  /// on to the request; where it cannot be made yet the button is off.
  Future<void> _showAccountDeletion() async {
    final canRequest = widget.onRequestAccountDeletion != null;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (context) => AppDialogBody(
        title: '계정 삭제',
        body:
            '7일 이내에 로그인하면 삭제가 취소되고 계정이 복구돼요.\n\n'
            '삭제 후에는 데이터를 복구할 수 없어요.',
        destructive: true,
        actions: <Widget>[
          AppButton(
            label: '취소',
            variant: AppButtonVariant.neutral,
            size: AppButtonSize.popup,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          AppButton(
            key: const ValueKey<String>('policy-account-deletion-request'),
            label: canRequest ? '삭제' : '잠시 후 이용 가능',
            size: AppButtonSize.popup,
            isDisabled: !canRequest,
            onPressed: canRequest
                ? () => Navigator.of(context).pop(true)
                : null,
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _submitDeletion();
  }

  Future<void> _submitDeletion() async {
    if (_deletionPending) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _deletionPending = true);
    try {
      await widget.onRequestAccountDeletion!();
    } catch (error, stack) {
      if (error is! AccountDeletionException) {
        reportError(error, stack, where: 'withdrawal');
      }
      _tell(
        messenger,
        error is AccountDeletionException
            ? error.message
            : failureLine(error, '계정 삭제 요청을 처리하지 못했어요. 잠시 후 다시 시도해 주세요.'),
      );
    } finally {
      if (mounted) setState(() => _deletionPending = false);
    }
  }
}

/// Shows [message] through [messenger], the app's own, which stays when
/// the page that asked has been left.
void _tell(ScaffoldMessengerState? messenger, String message) => messenger
  ?..hideCurrentSnackBar()
  ..showSnackBar(appSnackBar(message));

class _PolicyDocumentRow extends StatelessWidget {
  const _PolicyDocumentRow({
    required this.title,
    required this.onPressed,
    this.showDivider = false,
  });

  final String title;
  final VoidCallback onPressed;
  final bool showDivider;

  @override
  Widget build(BuildContext context) => AppListRow(
    title: title,
    onPressed: onPressed,
    density: AppListRowDensity.compact,
    inset: AppListRowInset.none,
    showDivider: showDivider,
  );
}
