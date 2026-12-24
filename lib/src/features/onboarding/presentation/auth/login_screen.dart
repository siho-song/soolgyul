import 'package:flutter/material.dart';
import '../../../../design/app_layout.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/edge_fade.dart';
import '../../../auth/data/social_auth_service.dart';
import 'social_login_actions.dart';

/// The app's login, the first page it shows without a session. The web
/// never logs in: its onboarding ends by sending the visitor to the app.
class OnboardingLoginScreen extends StatelessWidget {
  const OnboardingLoginScreen({
    required this.onLogin,
    this.busy = false,
    this.webCard,
    super.key,
  });

  final Future<void> Function(SocialAuthProvider provider) onLogin;

  /// A session has arrived and the app is being entered.
  final bool busy;
  final Widget? webCard;

  static const _headline = '나한테 맞는 술\n결이가 같이 골라 드릴게요';
  static const _description = '3초 만에 시작할 수 있어요';

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!AppLayout.isViewportReady(constraints)) {
          return const SizedBox.shrink();
        }

        final screenLayout = AppScreenLayout.fromConstraints(constraints);
        final horizontalPadding = screenLayout.horizontalPadding;
        const topPadding = 24.0;
        final heroHeight = screenLayout.scaledHeight(
          ratio: .18,
          minimum: 150,
          maximum: 200,
        );

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            topPadding,
            horizontalPadding,
            AppSpacing.xxl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              if (webCard case final preview?)
                preview
              else ...[
                const Text(
                  _headline,
                  textAlign: TextAlign.center,
                  style: AppTextStyle(
                    fontSize: 15,
                    height: 1.6,
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                EdgeFade(
                  top: .1,
                  bottom: .2,
                  sides: .08,
                  child: Image.asset(
                    'assets/images/login/login_hero.png',
                    height: heroHeight,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxxl),
                const Text(
                  '간편하게 시작하기',
                  textAlign: TextAlign.center,
                  style: AppTextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                const Text(
                  _description,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.body,
                ),
              ],
              const SizedBox(height: AppSpacing.xxl),
              SocialLoginActions(onLogin: onLogin, busy: busy),
            ],
          ),
        );
      },
    );
  }
}
