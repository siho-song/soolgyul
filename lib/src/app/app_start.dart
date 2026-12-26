import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/errors/error_report.dart';
import '../design/app_theme.dart';
import '../design/app_tokens.dart';
import '../design/app_typography.dart';
import '../widgets/app_button.dart';
import '../widgets/app_paper.dart';
import '../widgets/app_splash.dart';
import '../widgets/failure_words.dart';
import 'web_app_ready_stub.dart'
    if (dart.library.js_interop) 'web_app_ready_web.dart';

/// Gets the app ready and then shows it. Whatever [start] needs (the server
/// client, the phone's secure storage, a login SDK) can fail or be refused
/// on a given phone; the member is then told and can try again, where the
/// launch screen used to stay for good.
///
/// With [splash] the brand comes in on the cream ground meanwhile, and the app
/// opens only once it has been shown ([AppSplash.shown]). In a browser the page
/// itself shows the same until the first frame (web/index.html), and that frame
/// waits for the app: one walk from the first moment to the first screen.
class AppStart extends StatefulWidget {
  const AppStart({required this.start, this.splash = false, super.key});

  final bool splash;

  /// Prepares everything and gives the app. Runs again on a retry, so each
  /// step must stand being run twice.
  final Future<Widget> Function() start;

  @override
  State<AppStart> createState() => _AppStartState();
}

class _AppStartState extends State<AppStart> {
  Widget? _app;

  /// What the start failed with; null while it has not.
  Object? _failure;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      final binding = WidgetsBinding.instance;
      binding.deferFirstFrame();
      _run().whenComplete(() {
        binding.addPostFrameCallback((_) {
          if (mounted) dismissWebSplash();
        });
        binding.allowFirstFrame();
      });
    } else {
      _run();
    }
  }

  /// Done once the brand has been shown; done at once without it.
  late final Future<void> _splashShown = widget.splash && !kIsWeb
      ? Future<void>.delayed(AppSplash.shown)
      : Future<void>.value();

  Future<void> _run() async {
    try {
      final app = await widget.start();
      await _splashShown;
      if (mounted) setState(() => _app = app);
    } catch (error, stack) {
      reportError(error, stack, where: 'start');
      if (mounted) setState(() => _failure = error);
    }
  }

  void _retry() {
    setState(() => _failure = null);
    _run();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: appStatusBarStyle,
      child: _app ?? _startScreen(),
    );
  }

  Widget _startScreen() {
    final failure = _failure;
    final words = failureWords(
      failure,
      title: '앱을 시작하지 못했어요',
      description: '다시 시도해 주세요.',
    );
    return MaterialApp(
      title: '술결',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      builder: fixedTextScale,
      home: Scaffold(
        body: failure != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        words.title,
                        style: AppTextStyles.sectionTitle,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        words.description!,
                        style: AppTextStyles.body,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      AppButton(
                        key: const ValueKey<String>('app-start-retry'),
                        label: '다시 시도',
                        onPressed: _retry,
                      ),
                    ],
                  ),
                ),
              )
            // The app's own loading screen follows within a moment.
            : widget.splash && !kIsWeb
            ? const AppPaper(child: AppSplash())
            : const SizedBox.expand(),
      ),
    );
  }
}

/// What stands in for a part of a screen that could not be drawn. A debug
/// run keeps Flutter's red box, which says what went wrong.
Widget brokenView(FlutterErrorDetails details) => const ColoredBox(
  color: AppColors.surfaceCanvas,
  child: Center(
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          '화면을 표시하지 못했어요.\n앱을 다시 실행해 주세요.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 15,
            height: 1.5,
            decoration: TextDecoration.none,
            fontWeight: FontWeight.w400,
          ),
        ),
      ),
    ),
  ),
);
