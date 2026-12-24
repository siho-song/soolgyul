import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderCustomSingleChildLayoutBox;

import '../../../../design/app_tokens.dart';
import '../../../../design/start_flow_tokens.dart';
import '../../../../navigation/app_route.dart';
import '../../../../widgets/app_term_tooltip.dart';
import '../../../../widgets/kept_text.dart';

part 'home_tour_layer.dart';

/// The home's first tour, a step at a time over the page it is on: what is
/// lit there is the one thing to touch, and 결이 says what it is for. It
/// starts on home and ends on the first card, opened on its 테이스팅 노트.
enum HomeTourStep {
  search(AppRoute.home),
  result(AppRoute.tasteFitSearch),
  verdict(AppRoute.tasteFitDetail),
  record(AppRoute.home),

  /// The first card's 테이스팅 노트, what was told of the drink.
  note(AppRoute.onboardingResult),

  /// The reasons on its other tab.
  card(AppRoute.onboardingResult),

  /// An explained word of them, with its balloon open.
  term(AppRoute.onboardingResult);

  const HomeTourStep(this.route);

  final AppRoute route;
}

/// What the first card holds, which decides the last steps and their words:
/// a 테이스팅 노트, reasons it was [liked], reasons it was a [burden], and an
/// explained word among them.
typedef HomeTourCard = ({bool note, bool liked, bool burden, bool term});

/// Where the tour is, and what each step lights. It tells its listeners of
/// every step.
class HomeTour extends ChangeNotifier {
  static const _wholeCard = (note: true, liked: true, burden: true, term: true);

  final _spots = <_TourSpotState>[];
  HomeTourStep? _step;
  HomeTourCard _card = _wholeCard;
  String _nickname = '';
  bool _sawNote = false;

  /// Null while no tour runs.
  HomeTourStep? get step => _step;

  /// Whether the tour has shown the note: nothing offers to fill it in
  /// after that.
  bool get sawNote => _sawNote;

  /// The steps this tour takes: a card without a note or without an
  /// explained word has none for them.
  List<HomeTourStep> get steps => <HomeTourStep>[
    for (final step in HomeTourStep.values)
      if ((step != HomeTourStep.note || _card.note) &&
          (step != HomeTourStep.term || _card.term))
        step,
  ];

  /// Starts at the first step, for a member called [nickname] whose first
  /// card is [card].
  void begin(HomeTourCard card, {required String nickname}) {
    _card = card;
    _nickname = nickname;
    goTo(HomeTourStep.values.first);
  }

  void goTo(HomeTourStep step) {
    _step = step;
    if (step == HomeTourStep.note) _sawNote = true;
    notifyListeners();
  }

  /// The step after this one; false after the last, where it stays.
  bool goOn() {
    final all = steps;
    final next = _step == null ? 0 : all.indexOf(_step!) + 1;
    if (next >= all.length) return false;
    goTo(all[next]);
    return true;
  }

  void end() {
    if (_step == null) return;
    _step = null;
    notifyListeners();
  }

  /// Ends it for an account that left, which the next one is not told of.
  void forget() {
    _sawNote = false;
    end();
  }

  /// The step's spot on screen, the first down the page of several.
  _TourSpotState? _spotOf(HomeTourStep? step) {
    _TourSpotState? first;
    for (final spot in _spots) {
      final rect = spot.widget.step == step ? spot.rect : null;
      if (rect == null) continue;
      final before = first?.rect;
      if (before == null ||
          rect.top < before.top ||
          (rect.top == before.top && rect.left < before.left)) {
        first = spot;
      }
    }
    return first;
  }
}

/// Lets the pages under it name what the tour lights, and follow its steps.
class HomeTourScope extends InheritedNotifier<HomeTour> {
  const HomeTourScope({required HomeTour tour, required super.child, super.key})
    : super(notifier: tour);

  /// The tour, or null on a screen shown outside the app's flow. The caller
  /// is built again, and its `didChangeDependencies` called, at each step.
  static HomeTour? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeTourScope>()?.notifier;
}

/// What the tour lights at [step]; [onTap] is what touching it does. Of
/// several for a step the first down the page is lit, and one on a tab
/// behind another waits. Outside the app's flow it is only its child.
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
    final tour = HomeTourScope.maybeOf(context);
    if (tour == _tour) return;
    _tour?._spots.remove(this);
    _tour = tour?.._spots.add(this);
  }

  @override
  void dispose() {
    _tour?._spots.remove(this);
    super.dispose();
  }

  /// Where it is; null while it is not on screen.
  Rect? get rect {
    if (!mounted || !Visibility.of(context)) return null;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return null;
    // A word in a line of text is drawn at the text's scale.
    return MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
