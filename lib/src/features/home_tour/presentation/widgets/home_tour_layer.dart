part of 'home_tour.dart';

/// 결이's words at a step.
({String title, String body}) _wordsOf(HomeTour tour, HomeTourStep step) =>
    switch (step) {
      HomeTourStep.search => (
        title: '여기를 눌러 궁금한 술을 찾아볼까요?',
        body: '검색하거나 사진으로 찾을 수 있어요',
      ),
      HomeTourStep.result => (
        title: '제 얼굴을 보면\n입맛에 맞는지 알 수 있어요',
        body: '궁금한 술을 하나 눌러 볼까요?',
      ),
      HomeTourStep.verdict => (
        title: '술의 상세 정보와 판정 이유를\n세세하게 볼 수 있어요',
        body: '아래 저장 버튼을 누르시면\n제가 술 저장고에 쏙 넣어드린답니다',
      ),
      HomeTourStep.record => (
        title: '이번에는 기록하기를 눌러 볼까요?',
        body: '첫술에 대한 기록을 제가 갖고 있어서\n결과를 정리해뒀어요',
      ),
      HomeTourStep.note => (
        title: '알려 주신 맛을\n제가 노트로 정리해 뒀어요',
        body: '언제든 고칠 수 있고, 총평도 남기시면\n그날의 감상을 더 생생하게\n기억하실 수 있을 거예요',
      ),
      HomeTourStep.card => _cardWords(tour._card),
      HomeTourStep.term => (
        title: '어려울 수 있는 용어는\n제가 정리해뒀어요',
        body:
            '앞으로 책갈피 버튼을 누르시면\n'
            '${tour._nickname.isEmpty ? '나의' : '${tour._nickname}님'} 용어 사전에\n'
            '제가 쏙 넣어놓을게요',
      ),
    };

/// Only what the card holds is spoken of.
({String title, String body}) _cardWords(HomeTourCard card) {
  final title = switch (card) {
    (liked: true, burden: true, note: _, term: _) =>
      '좋게 느끼신 점, 부담으로 느끼신 점을\n풀어뒀어요',
    (liked: true, burden: false, note: _, term: _) => '좋게 느끼신 점을 풀어뒀어요',
    (liked: false, burden: true, note: _, term: _) => '부담으로 느끼신 점을 풀어뒀어요',
    _ => '이 한 잔을 카드로 정리해뒀어요',
  };
  final body = switch (card) {
    (term: true, note: _, liked: _, burden: _) => '밑줄 친 단어를 눌러볼까요?',
    (liked: false, burden: true, note: _, term: _) =>
      '다음 한 잔은 이 점을 피해서 찾아 드릴게요',
    (liked: true, burden: _, note: _, term: _) => '다음 한 잔을 찾을 때 참고할게요',
    _ => '맛을 알려 주시면 이유까지 풀어 드릴게요',
  };
  return (title: title, body: body);
}

/// What the bubble's button does.
enum _TourAction {
  skip('건너뛰기'),
  next('다음'),
  done('알겠어요');

  const _TourAction(this.label);

  final String label;

  /// A step that is touched to go on only offers to end the tour; one that
  /// is read goes on by its button.
  static _TourAction of(HomeTour tour, HomeTourStep step) => switch (step) {
    HomeTourStep.search || HomeTourStep.result || HomeTourStep.record => skip,
    HomeTourStep.card when tour._card.term => skip,
    HomeTourStep.term => done,
    HomeTourStep.verdict || HomeTourStep.note || HomeTourStep.card => next,
  };
}

/// Where the step's spot is, and beside it the word it asks to touch or
/// that word's balloon.
typedef _Lit = ({Rect spot, Rect? word, Rect? balloon});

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

  /// The button of a step that is only read.
  final VoidCallback onNext;

  @override
  State<HomeTourLayer> createState() => _HomeTourLayerState();
}

class _HomeTourLayerState extends State<HomeTourLayer> {
  Timer? _looking;
  HomeTourStep? _shownStep;
  _Lit? _last;
  _Lit? _lit;
  bool _brought = false;

  /// Whether the word's balloon was opened for this step, and where it is
  /// in the tree once found.
  bool _opened = false;
  Element? _balloon;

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
    _opened = false;
    _balloon = null;
    _looking?.cancel();
    _looking = step == null
        ? null
        : Timer.periodic(StartFlow.tourLookEvery, (_) => _look());
    if (mounted && _lit != null) setState(() => _lit = null);
  }

  void _look() {
    if (!mounted) return;
    final step = widget.tour.step;
    final spot = widget.tour._spotOf(step);
    final rect = spot?.rect;
    if (spot != null && rect != null && !_brought) {
      _brought = true;
      // The search opens with its keyboard up, over what is lit.
      FocusManager.instance.primaryFocus?.unfocus();
      if (_bring(step!, spot, rect)) return;
    }
    final now = spot == null || rect == null
        ? null
        : (
            spot: rect,
            word: step == HomeTourStep.card
                ? widget.tour._spotOf(HomeTourStep.term)?.rect
                : null,
            balloon: _opened ? _balloonRect(spot.context) : null,
          );
    final still = now == _last ? now : null;
    _last = now;
    if (still != null && step == HomeTourStep.term && !_opened) {
      _opened = true;
      spot!.widget.onTap?.call();
      return;
    }
    if (still != _lit) setState(() => _lit = still);
  }

  /// Scrolls the spot to where the bubble fits beside it; whether it may
  /// have moved.
  bool _bring(HomeTourStep step, _TourSpotState spot, Rect rect) {
    switch (step) {
      case HomeTourStep.verdict:
        unawaited(Scrollable.ensureVisible(spot.context, alignment: .2));
        return true;
      case HomeTourStep.note:
        unawaited(
          Scrollable.ensureVisible(
            spot.context,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          ),
        );
        return true;
      case HomeTourStep.term:
        final height = MediaQuery.sizeOf(context).height;
        if (rect.top > height * .2 && rect.bottom < height * .65) return false;
        unawaited(Scrollable.ensureVisible(spot.context, alignment: .4));
        return true;
      case _:
        return false;
    }
  }

  /// The open balloon's box: it lies over the pages, in the same overlay as
  /// the page of [word].
  Rect? _balloonRect(BuildContext word) {
    if (_balloon?.mounted != true) {
      _balloon = null;
      void find(Element element) {
        if (_balloon != null) return;
        if (element.widget is TermTooltipLayer) {
          _balloon = element;
        } else {
          element.visitChildren(find);
        }
      }

      Overlay.of(word).context.visitChildElements(find);
    }
    RenderCustomSingleChildLayoutBox? placed;
    void place(Element element) {
      if (placed != null) return;
      if (element.renderObject
          case final RenderCustomSingleChildLayoutBox box) {
        placed = box;
      } else {
        element.visitChildren(place);
      }
    }

    _balloon?.visitChildren(place);
    final box = placed?.child;
    if (box == null || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.tour.step;
    final places = _lit;
    if (step == null || places == null) return const SizedBox.shrink();
    final action = _TourAction.of(widget.tour, step);
    final screen = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final lit = places.spot.inflate(
      step == HomeTourStep.term
          ? StartFlow.tourWordAround
          : StartFlow.tourAround,
    );
    // The bubble stands clear of the balloon too.
    final beside = switch (places.balloon) {
      final balloon? => lit.expandToInclude(balloon),
      null => lit,
    };
    final room = step == HomeTourStep.card
        ? StartFlow.tourCardRoom
        : StartFlow.tourRoom;
    final fitsAbove = beside.top - room > safe.top;
    // Over the note and the card's reasons, which run on down the page.
    final overPage = switch (step) {
      HomeTourStep.note => true,
      HomeTourStep.card => widget.tour._card.liked || widget.tour._card.burden,
      _ => false,
    };
    final below =
        !(overPage && fitsAbove) &&
        beside.bottom + room < screen.height - safe.bottom;
    final above = !below && fitsAbove;
    final pointsAt = switch (places.balloon) {
      // At the balloon's bookmark, when that is the side it stands on.
      final balloon?
          when below ? balloon.bottom > lit.bottom : balloon.top < lit.top =>
        balloon.right - StartFlow.tourBookmarkIn,
      _ => lit.center.dx,
    };
    final steps = widget.tour.steps;
    final bubble = _Bubble(
      words: _wordsOf(widget.tour, step),
      count: '${steps.indexOf(step) + 1}/${steps.length}',
      action: action,
      arrow: below || above ? (up: below, at: pointsAt) : null,
      onAction: action == _TourAction.skip ? widget.tour.end : widget.onNext,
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
                  if (action != _TourAction.skip ||
                      !lit.contains(touch.localPosition)) {
                    return;
                  }
                  widget.onSpot(step, widget.tour._spotOf(step)?.widget.onTap);
                },
                child: CustomPaint(
                  painter: _DimPainter(
                    lit: lit,
                    word: places.word,
                    balloon: places.balloon,
                  ),
                ),
              ),
            ),
            Positioned(
              left: AppSpacing.socialX,
              right: AppSpacing.socialX,
              top: below ? beside.bottom + AppSpacing.s14 : null,
              bottom: below
                  ? null
                  : above
                  ? screen.height - beside.top + AppSpacing.s14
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
  const _DimPainter({required this.lit, this.word, this.balloon});

  final Rect lit;

  /// The word on the lit card that is to be touched, marked.
  final Rect? word;

  /// The open balloon, lit beside its word.
  final Rect? balloon;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = RRect.fromRectAndRadius(
      lit,
      Radius.circular(
        lit.height / 2 < AppRadii.sheet ? lit.height / 2 : AppRadii.sheet,
      ),
    );
    final dim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(hole);
    if (balloon case final balloon?) {
      dim.addPath(_balloonPath(balloon), Offset.zero);
    }
    canvas
      ..drawPath(dim, Paint()..color = StartFlow.tourDim)
      ..drawRRect(
        hole,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = AppColors.textOnPrimary,
      );
    if (word case final word? when lit.overlaps(word)) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          word.inflate(AppSpacing.xxs),
          const Radius.circular(AppRadii.sm),
        ),
        Paint()
          ..color = StartFlow.tourWord
          ..blendMode = BlendMode.multiply,
      );
    }
  }

  /// The balloon without the strip beside its tail.
  Path _balloonPath(Rect balloon) {
    const tail = StartFlow.tourBalloonTail;
    final above = balloon.center.dy < lit.center.dy;
    final box = above
        ? Rect.fromLTRB(
            balloon.left,
            balloon.top,
            balloon.right,
            balloon.bottom - tail.height,
          )
        : Rect.fromLTRB(
            balloon.left,
            balloon.top + tail.height,
            balloon.right,
            balloon.bottom,
          );
    final (edge, tip) = above
        ? (box.bottom, balloon.bottom)
        : (box.top, balloon.top);
    final at = lit.center.dx;
    return Path()
      ..addRRect(
        RRect.fromRectAndRadius(box, const Radius.circular(AppRadii.control)),
      )
      ..moveTo(at - tail.width / 2, edge)
      ..lineTo(at, tip)
      ..lineTo(at + tail.width / 2, edge)
      ..close();
  }

  @override
  bool shouldRepaint(_DimPainter oldDelegate) =>
      oldDelegate.lit != lit ||
      oldDelegate.word != word ||
      oldDelegate.balloon != balloon;
}

/// 결이's words for a step, how far the tour is, and its one button.
class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.words,
    required this.count,
    required this.action,
    required this.arrow,
    required this.onAction,
  });

  final ({String title, String body}) words;
  final String count;
  final _TourAction action;

  /// Which side the arrow is on, and where it points, from the screen's
  /// left; null for a spot too tall to stand beside.
  final ({bool up, double at})? arrow;
  final VoidCallback onAction;

  static const _arrow = 16.0;

  @override
  Widget build(BuildContext context) {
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
                      KeptText(words.title, style: StartFlow.tourTitle),
                      const SizedBox(height: AppSpacing.xs),
                      KeptText(words.body, style: StartFlow.tourBody),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(count, style: StartFlow.tourCount),
                          ),
                          TextButton(
                            key: const ValueKey<String>('home-tour-action'),
                            onPressed: onAction,
                            child: Text(
                              action.label,
                              style: action == _TourAction.skip
                                  ? StartFlow.tourBody.copyWith(
                                      fontWeight: FontWeight.w400,
                                      color: StartFlow.tourQuiet,
                                    )
                                  : StartFlow.tourBody.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textOnPrimary,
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
