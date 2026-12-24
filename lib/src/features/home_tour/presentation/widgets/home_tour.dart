import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/start_flow_tokens.dart';
import '../../../../navigation/app_route.dart';
import '../../../../widgets/kept_text.dart';

/// The home's first tour, a step a page: what is lit on [route] is the one
/// thing to touch, and 결이 says what it is for.
enum HomeTourStep {
  search(AppRoute.home, '여기를 눌러 궁금한 술을 찾아볼까요?', '검색하거나 사진으로 찾을 수 있어요'),
  result(
    AppRoute.tasteFitSearch,
    '제 얼굴을 보면\n입맛에 맞는지 알 수 있어요',
    '궁금한 술을 하나 눌러 볼까요?',
  ),

  /// The verdict is only read: 다음 goes on.
  verdict(
    AppRoute.tasteFitDetail,
    '술의 상세 정보와 판정 이유를\n세세하게 볼 수 있어요',
    '아래 저장 버튼을 누르시면\n제가 술 저장고에 쏙 넣어드린답니다',
  ),
  record(
    AppRoute.home,
    '이번에는 기록하기를 눌러 볼까요?',
    '첫술에 대한 기록을 제가 갖고 있어서\n결과를 정리해뒀어요',
  );

  const HomeTourStep(this.route, this.title, this.body);

  final AppRoute route;
  final String title;
  final String body;
}

/// Where the tour is, and what each step lights.
class HomeTour extends ChangeNotifier {
  final _spots = <HomeTourStep, _TourSpotState>{};
  HomeTourStep? _step;

  /// Null while no tour runs.
  HomeTourStep? get step => _step;

  void goTo(HomeTourStep step) {
    _step = step;
    notifyListeners();
  }

  void end() {
    if (_step == null) return;
    _step = null;
    notifyListeners();
  }
}

/// Lets the pages under it name what the tour lights.
class HomeTourScope extends InheritedWidget {
  const HomeTourScope({required this.tour, required super.child, super.key});

  final HomeTour tour;

  @override
  bool updateShouldNotify(HomeTourScope oldWidget) => tour != oldWidget.tour;
}

/// What the tour lights at [step]; [onTap] is what touching it does. Outside
/// the app's flow it is only its child.
class TourSpot extends StatefulWidget {
  const TourSpot({
    required this.step,
    required this.child,
    this.onTap,
    super.key,
  });

  final HomeTourStep step;
  final VoidCallback? onTap;
  final Widget child;

  @override
  State<TourSpot> createState() => _TourSpotState();
}

class _TourSpotState extends State<TourSpot> {
  HomeTour? _tour;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tour = context.dependOnInheritedWidgetOfExactType<HomeTourScope>()?.tour;
    _tour?._spots[widget.step] = this;
  }

  @override
  void dispose() {
    if (_tour?._spots[widget.step] == this) _tour?._spots.remove(widget.step);
    super.dispose();
  }

  Rect? get rect {
    final box = mounted ? context.findRenderObject() as RenderBox? : null;
    if (box == null || !box.hasSize || !box.attached) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The tour over the pages: everything is dimmed but the step's spot, and
/// only the spot and the bubble's button take a touch. Until the spot is on
/// screen and still, nothing is drawn and the page is as it always is.
class HomeTourLayer extends StatefulWidget {
  const HomeTourLayer({
    required this.tour,
    required this.onSpot,
    required this.onNext,
    super.key,
  });

  final HomeTour tour;

  /// The step's spot was touched; the second value does what it always does.
  final void Function(HomeTourStep step, VoidCallback? tap) onSpot;

  /// 다음 of a step that is only read.
  final VoidCallback onNext;

  @override
  State<HomeTourLayer> createState() => _HomeTourLayerState();
}

class _HomeTourLayerState extends State<HomeTourLayer> {
  static const _around = 6.0;
  static const _bubbleRoom = 210.0;

  Timer? _looking;
  HomeTourStep? _shownStep;
  Rect? _last;
  Rect? _rect;
  bool _brought = false;

  @override
  void initState() {
    super.initState();
    widget.tour.addListener(_stepChanged);
    _stepChanged();
  }

  @override
  void dispose() {
    widget.tour.removeListener(_stepChanged);
    _looking?.cancel();
    super.dispose();
  }

  void _stepChanged() {
    final step = widget.tour.step;
    if (step == _shownStep) return;
    _shownStep = step;
    _last = null;
    _brought = false;
    _looking?.cancel();
    _looking = step == null
        ? null
        : Timer.periodic(StartFlow.tourLookEvery, (_) => _look());
    if (mounted && _rect != null) setState(() => _rect = null);
  }

  void _look() {
    if (!mounted) return;
    final spot = widget.tour._spots[widget.tour.step];
    final now = spot?.rect;
    if (now != null && !_brought) {
      _brought = true;
      // The search opens with its keyboard up, over what is lit.
      FocusManager.instance.primaryFocus?.unfocus();
      if (widget.tour.step == HomeTourStep.verdict) {
        unawaited(Scrollable.ensureVisible(spot!.context, alignment: .2));
        return;
      }
    }
    final still = now == _last ? now : null;
    _last = now;
    if (still != _rect) setState(() => _rect = still);
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.tour.step;
    final spot = _rect;
    if (step == null || spot == null) return const SizedBox.shrink();
    final screen = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final lit = spot.inflate(_around);
    final below = lit.bottom + _bubbleRoom < screen.height - safe.bottom;
    final above = !below && lit.top - _bubbleRoom > safe.top;
    final bubble = _Bubble(
      step: step,
      arrow: below || above ? (up: below, at: lit.center.dx) : null,
      onAction: step == HomeTourStep.verdict ? widget.onNext : widget.tour.end,
    );
    return Positioned.fill(
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                key: const ValueKey<String>('home-tour-dim'),
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTapUp: (touch) {
                  if (!lit.contains(touch.localPosition)) return;
                  if (step == HomeTourStep.verdict) return;
                  widget.onSpot(step, widget.tour._spots[step]?.widget.onTap);
                },
                child: CustomPaint(painter: _DimPainter(lit)),
              ),
            ),
            Positioned(
              left: AppSpacing.socialX,
              right: AppSpacing.socialX,
              top: below ? lit.bottom + AppSpacing.s14 : null,
              bottom: below
                  ? null
                  : above
                  ? screen.height - lit.top + AppSpacing.s14
                  : safe.bottom + AppSpacing.xxl,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: bubble,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DimPainter extends CustomPainter {
  const _DimPainter(this.lit);

  final Rect lit;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = RRect.fromRectAndRadius(
      lit,
      Radius.circular(
        lit.height / 2 < AppRadii.sheet ? lit.height / 2 : AppRadii.sheet,
      ),
    );
    canvas
      ..drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Offset.zero & size)
          ..addRRect(hole),
        Paint()..color = StartFlow.tourDim,
      )
      ..drawRRect(
        hole,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = AppColors.textOnPrimary,
      );
  }

  @override
  bool shouldRepaint(_DimPainter oldDelegate) => oldDelegate.lit != lit;
}

/// 결이's words for a step, how far the tour is, and its one button.
class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.step,
    required this.arrow,
    required this.onAction,
  });

  final HomeTourStep step;

  /// Which side the arrow is on, and where it points, from the screen's
  /// left; null for a spot too tall to stand beside.
  final ({bool up, double at})? arrow;
  final VoidCallback onAction;

  static const _arrow = 16.0;

  @override
  Widget build(BuildContext context) {
    final next = step == HomeTourStep.verdict;
    return Semantics(
      container: true,
      liveRegion: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final screen = MediaQuery.sizeOf(context).width;
          final left = (screen - constraints.maxWidth) / 2;
          return Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              if (arrow case final arrow?)
                Positioned(
                  left: (arrow.at - left - _arrow / 2).clamp(
                    AppSpacing.xxl,
                    constraints.maxWidth - AppSpacing.xxl - _arrow,
                  ),
                  top: arrow.up ? -_arrow / 2 + 1 : null,
                  bottom: arrow.up ? null : -_arrow / 2 + 1,
                  child: Transform.rotate(
                    angle: .785,
                    child: const ColoredBox(
                      color: AppColors.actionPrimary,
                      child: SizedBox.square(dimension: _arrow),
                    ),
                  ),
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.actionPrimary,
                  borderRadius: BorderRadius.circular(AppRadii.noteCard),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    AppSpacing.lg,
                    AppSpacing.md,
                    AppSpacing.xs,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      KeptText(step.title, style: StartFlow.tourTitle),
                      const SizedBox(height: AppSpacing.xs),
                      KeptText(step.body, style: StartFlow.tourBody),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              '${step.index + 1}/${HomeTourStep.values.length}',
                              style: StartFlow.tourCount,
                            ),
                          ),
                          TextButton(
                            key: const ValueKey<String>('home-tour-action'),
                            onPressed: onAction,
                            child: Text(
                              next ? '다음' : '건너뛰기',
                              style: next
                                  ? StartFlow.tourBody.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textOnPrimary,
                                    )
                                  : StartFlow.tourBody.copyWith(
                                      color: StartFlow.tourQuiet,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
