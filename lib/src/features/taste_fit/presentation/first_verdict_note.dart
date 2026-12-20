import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_sheet.dart';
import '../data/taste_fit_verdict.dart';

const firstVerdictNoteTitle = '마신 술이 쌓일수록 내 취향이 선명해져요';
const firstVerdictNoteBody =
    '좋았던 술도 아쉬웠던 술도 한 병씩 남겨 두세요. 내 술 기록이 차곡차곡 쌓이고, '
    '다음에 살 술이 맞을지도 더 정확히 짚어드려요.';

/// Tells the member, once, that the verdict they just saw sharpens as they
/// record more bottles, the liked and the minded alike. Only 확인 closes it.
Future<void> showFirstVerdictNoteSheet(BuildContext context) =>
    showAppSheet<void>(
      context: context,
      builder: (_) => const FirstVerdictNoteSheet(),
    );

class FirstVerdictNoteSheet extends StatelessWidget {
  const FirstVerdictNoteSheet({super.key});

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: appSheetPadding(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text(firstVerdictNoteTitle, style: AppTextStyles.sheetTitle),
          const SizedBox(height: AppSpacing.md),
          const Text(firstVerdictNoteBody, style: AppTextStyles.sheetBody),
          const SizedBox(height: AppSpacing.xxl),
          AppButton(
            key: const ValueKey<String>('first-verdict-note-ok'),
            label: '확인',
            size: AppButtonSize.sheet,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    ),
  );
}

/// Whether [verdict] wears a face: a bottle the server could judge.
bool wearsFitFace(TasteFitVerdict verdict) =>
    verdict.badge != TasteFitBadge.noInfo &&
    verdict.badge != TasteFitBadge.unknown;

/// Where a page that shows verdicts reports them: the app hands it down
/// over its pages. Without one (a test, a page shown alone) nothing happens.
class FirstVerdictNoteScope extends InheritedWidget {
  const FirstVerdictNoteScope({
    required this.onVerdictShown,
    required super.child,
    super.key,
  });

  /// A verdict is on screen in [page].
  final ValueChanged<BuildContext> onVerdictShown;

  static FirstVerdictNoteScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<FirstVerdictNoteScope>();

  @override
  bool updateShouldNotify(FirstVerdictNoteScope oldWidget) => false;
}

/// Reports to [FirstVerdictNoteScope], once, the first time [showing] is
/// true: the page around it has a verdict on screen.
class FirstVerdictWatch extends StatefulWidget {
  const FirstVerdictWatch({
    required this.showing,
    required this.child,
    super.key,
  });

  final bool showing;
  final Widget child;

  @override
  State<FirstVerdictWatch> createState() => _FirstVerdictWatchState();
}

class _FirstVerdictWatchState extends State<FirstVerdictWatch> {
  bool _reported = false;

  @override
  void initState() {
    super.initState();
    _reportWhenShowing();
  }

  @override
  void didUpdateWidget(FirstVerdictWatch oldWidget) {
    super.didUpdateWidget(oldWidget);
    _reportWhenShowing();
  }

  void _reportWhenShowing() {
    if (_reported || !widget.showing) return;
    _reported = true;
    // After the frame that draws the verdict.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      FirstVerdictNoteScope.maybeOf(context)?.onVerdictShown(context);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
