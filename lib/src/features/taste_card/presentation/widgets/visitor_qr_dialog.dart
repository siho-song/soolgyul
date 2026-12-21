import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../design/app_tokens.dart';
import '../../../../widgets/app_button.dart';
import '../../../../widgets/app_dialog.dart';

/// On a computer, where the app cannot be installed: the card's own page as
/// a code for the phone's camera. The phone opens the same card there and
/// goes on to the app from it as if the card had been made on the phone.
Future<void> showVisitorQrDialog(BuildContext context, Uri link) =>
    showAppDialog<void>(
      context: context,
      // A computer's screen is wide: the popup keeps a phone popup's width.
      builder: (context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: AppDialogBody(
            key: const ValueKey<String>('visitor-qr-dialog'),
            title: '휴대폰으로 이어 보기',
            body: '휴대폰으로 QR코드를 인식하고 앱에서 결과를 이어볼 수 있어요.',
            centered: true,
            below: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.lg),
              child: Center(
                child: ColoredBox(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: VisitorQrCode(link),
                  ),
                ),
              ),
            ),
            actions: <Widget>[
              AppButton(
                key: const ValueKey<String>('visitor-qr-close'),
                label: '닫기',
                size: AppButtonSize.popup,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );

/// The code of the card's page, large and plain enough to read off a screen.
class VisitorQrCode extends StatelessWidget {
  const VisitorQrCode(this.link, {super.key});

  final Uri link;

  @override
  Widget build(BuildContext context) => QrImageView(
    key: const ValueKey<String>('visitor-qr-code'),
    data: link.toString(),
    size: 300,
    // The ticket makes a long link; the lowest correction keeps the squares
    // large enough to read off a screen.
    errorCorrectionLevel: QrErrorCorrectLevel.L,
    backgroundColor: Colors.white,
  );
}
