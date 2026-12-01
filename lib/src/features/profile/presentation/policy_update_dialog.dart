import 'package:flutter/material.dart';

import '../../../core/errors/error_report.dart';
import '../../../design/app_tokens.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_dialog.dart';
import 'legal_document_link.dart';

/// Asked of a member who signed up under an earlier version of the terms or
/// the privacy policy, when the app opens after a new one: what changed,
/// the documents to read, and 동의하기. It closes no other way; 로그아웃
/// leaves the account instead.
///
/// 동의하기 turns into a spinner until [onAgree] has finished, then the
/// popup closes with true. One that throws leaves the popup up to try again,
/// [onAgree] having said why. 로그아웃 closes it with false.
class PolicyUpdateDialog extends StatefulWidget {
  const PolicyUpdateDialog({
    required this.changes,
    required this.onAgree,
    required this.onOpenDocument,
    super.key,
  });

  /// The line or two the operator wrote on what changed; null when none.
  final String? changes;
  final Future<void> Function() onAgree;
  final ValueChanged<LegalDocument> onOpenDocument;

  @override
  State<PolicyUpdateDialog> createState() => _PolicyUpdateDialogState();
}

class _PolicyUpdateDialogState extends State<PolicyUpdateDialog> {
  bool _agreeing = false;

  Future<void> _agree() async {
    if (_agreeing) return;
    setState(() => _agreeing = true);
    try {
      await widget.onAgree();
    } catch (error, stack) {
      reportError(error, stack, where: 'policy update');
      if (mounted) setState(() => _agreeing = false);
      return;
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final changes = widget.changes ?? '서비스 이용약관과 개인정보 처리방침이 바뀌었어요.';
    return PopScope(
      canPop: false,
      child: AppDialogBody(
        title: '약관이 바뀌었어요',
        body: '$changes\n술결을 계속 이용하려면 바뀐 약관에 동의해 주세요.',
        below: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _DocumentLink(
              key: const ValueKey<String>('policy-update-terms'),
              label: '서비스 이용약관 보기',
              onPressed: () => widget.onOpenDocument(LegalDocument.terms),
            ),
            const SizedBox(height: AppSpacing.xxs),
            _DocumentLink(
              key: const ValueKey<String>('policy-update-privacy'),
              label: '개인정보 처리방침 보기',
              onPressed: () => widget.onOpenDocument(LegalDocument.privacy),
            ),
          ],
        ),
        actions: <Widget>[
          AppButton(
            key: const ValueKey<String>('policy-update-sign-out'),
            label: '로그아웃',
            variant: AppButtonVariant.neutral,
            size: AppButtonSize.popup,
            isDisabled: _agreeing,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          AppButton(
            key: const ValueKey<String>('policy-update-agree'),
            label: '동의하기',
            size: AppButtonSize.popup,
            isLoading: _agreeing,
            onPressed: _agree,
          ),
        ],
      ),
    );
  }
}

/// A document the popup asks about, opened in the browser.
class _DocumentLink extends StatelessWidget {
  const _DocumentLink({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => AppButton(
    label: label,
    variant: AppButtonVariant.tertiary,
    size: AppButtonSize.compact,
    widthMode: AppButtonWidthMode.intrinsic,
    onPressed: onPressed,
  );
}
