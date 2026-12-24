import 'package:flutter/material.dart';

import '../../../design/app_layout.dart';
import '../../../design/app_tokens.dart';
import '../../../design/start_flow_tokens.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/kept_text.dart';

/// The first page: 결이 with a glass, one line and the start button. In the
/// app it also leads a member to the login ([onLogin]); on the web it says
/// what one bottle gives, and opens again a card made within the day
/// ([onReopenCard]).
class OnboardingWelcomeScreen extends StatelessWidget {
  const OnboardingWelcomeScreen({
    required this.onStart,
    this.onLogin,
    this.onReopenCard,
    this.busy = false,
    super.key,
  });

  final VoidCallback onStart;

  /// 이미 계정이 있어요, in the app only.
  final VoidCallback? onLogin;
  final VoidCallback? onReopenCard;

  /// A login came back from the provider's page and the app is being
  /// entered: the page turns, and takes no press.
  final bool busy;

  @override
  Widget build(BuildContext context) => _FirstPage(
    title: onLogin == null ? '이 술, 나한테 맞을까?' : '나한테 맞는 술\n같이 찾아볼까요?',
    line: onLogin == null
        ? '마셔 본 술 한 병만 알려 주세요.\n내 입에 맞는 술을 순위로 보여 드릴게요'
        : null,
    actions: <Widget>[
      AppButton(
        key: const ValueKey<String>('onboarding-welcome-start'),
        label: '시작하기',
        size: AppButtonSize.prominent,
        isLoading: busy,
        onPressed: onStart,
      ),
      const SizedBox(height: AppSpacing.xs),
      SizedBox(
        height: AppSizes.headerButton,
        child: switch ((onLogin, onReopenCard)) {
          (final login?, _) => _QuietAction(
            key: const ValueKey<String>('onboarding-welcome-login'),
            label: '이미 계정이 있어요',
            onPressed: busy ? null : login,
          ),
          (_, final reopen?) => _QuietAction(
            key: const ValueKey<String>('onboarding-welcome-reopen-card'),
            label: '방금 본 결과 다시 보기',
            onPressed: reopen,
          ),
          _ => null,
        },
      ),
      const SizedBox(height: AppSpacing.sm),
    ],
  );
}

/// The first page of a visitor whose card from the web came along with the
/// app: 결이 knows it, and [onOpen] goes on to the drinks it finds.
class WebCardWelcomeScreen extends StatelessWidget {
  const WebCardWelcomeScreen({required this.onOpen, super.key});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => _FirstPage(
    title: '이미 만들어 두신\n카드가 있으시군요!',
    line: '맞는 술을 바로 찾아 드릴게요',
    actions: <Widget>[
      AppButton(
        key: const ValueKey<String>('web-card-open'),
        label: '맞는 술 보기',
        size: AppButtonSize.prominent,
        onPressed: onOpen,
      ),
      const SizedBox(height: AppSpacing.xl),
    ],
  );
}

/// 결이, a title with a [line] under it, and the [actions] at the foot.
class _FirstPage extends StatelessWidget {
  const _FirstPage({required this.title, required this.actions, this.line});

  final String title;
  final String? line;
  final List<Widget> actions;

  /// Below this the page scrolls.
  static const minimumHeight = 520.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (!AppLayout.isViewportReady(constraints)) {
        return const SizedBox.shrink();
      }
      final layout = AppScreenLayout.fromConstraints(constraints);
      final height = constraints.maxHeight < minimumHeight
          ? minimumHeight
          : constraints.maxHeight;
      return SingleChildScrollView(
        child: SizedBox(
          height: height,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: layout.horizontalPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Spacer(flex: 4),
                const _Hero(),
                const Spacer(flex: 2),
                KeptText(
                  title,
                  textAlign: TextAlign.center,
                  style: StartFlow.title,
                ),
                if (line case final line?) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  KeptText(
                    line,
                    textAlign: TextAlign.center,
                    style: StartFlow.lead,
                  ),
                ],
                const Spacer(flex: 5),
                ...actions,
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// 결이 with a glass, standing out of a cream circle.
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: <Widget>[
      const DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: StartFlow.heroGround,
        ),
        child: SizedBox.square(dimension: StartFlow.heroCircle),
      ),
      Image.asset(
        'assets/mascot/gyeol_glass.webp',
        height: StartFlow.heroPicture,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
      ),
    ],
  );
}

class _QuietAction extends StatelessWidget {
  const _QuietAction({required this.label, required this.onPressed, super.key});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      minimumSize: const Size.square(AppSizes.minimumTapTarget),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
    ),
    child: Text(label, style: StartFlow.quietAction),
  );
}
