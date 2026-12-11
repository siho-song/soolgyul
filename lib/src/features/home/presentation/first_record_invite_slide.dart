import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../design/app_tokens.dart';
import '../../../design/app_typography.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/kept_text.dart';

/// One slide of the first-record invite: a picture, the things read from
/// it (none when the picture says it all), and what that gives the member.
@immutable
class FirstRecordInviteSlide {
  const FirstRecordInviteSlide({
    required this.picture,
    required this.rows,
    required this.headline,
    required this.description,
    this.behind,
    this.scanned = false,
  });

  final String picture;

  /// A second page fanned out behind [picture], its right side showing.
  final String? behind;

  /// Whether the picture is a bottle in a camera's corner brackets, read by
  /// a scan line before the rows come.
  final bool scanned;

  final List<({String label, String value})> rows;
  final String headline;
  final String description;
}

/// When each part of a slide comes in, counted from the slide's start: the
/// picture, the scan line when the slide has one, then the rows one after
/// another, each with its check after it has landed.
class FirstRecordInviteTimeline {
  FirstRecordInviteTimeline(FirstRecordInviteSlide slide)
    : rowsStart = slide.scanned ? pictureFade + scan : pictureFade,
      _rows = slide.rows.length;

  static const pictureFade = AppDurations.slow;
  static final scan = AppDurations.slow * 2.5;
  static const rowEvery = AppDurations.slow;
  static const rowLands = AppDurations.standard;
  static const checkPops = AppDurations.standard;

  final Duration rowsStart;
  final int _rows;

  Duration rowStart(int index) => rowsStart + rowEvery * index;

  Duration get total =>
      _rows == 0 ? rowsStart : rowStart(_rows - 1) + rowLands + checkPops;

  /// The part of the whole between [from] and [from] + [length].
  Interval part(Duration from, Duration length, {Curve curve = Curves.linear}) {
    final whole = total.inMicroseconds;
    return Interval(
      from.inMicroseconds / whole,
      (from + length).inMicroseconds / whole,
      curve: curve,
    );
  }
}

/// A slide and its sequence. The sequence plays from its start each time
/// [run] changes and tells [onDone] when it has ended; with [still] the
/// slide shows its end at once and tells nothing.
class FirstRecordInviteSlideView extends StatefulWidget {
  const FirstRecordInviteSlideView({
    required this.index,
    required this.slide,
    required this.run,
    required this.still,
    required this.pictureWidth,
    required this.onDone,
    super.key,
  });

  final int index;
  final FirstRecordInviteSlide slide;
  final int run;
  final bool still;
  final double pictureWidth;
  final VoidCallback onDone;

  @override
  State<FirstRecordInviteSlideView> createState() =>
      _FirstRecordInviteSlideViewState();
}

class _FirstRecordInviteSlideViewState extends State<FirstRecordInviteSlideView>
    with SingleTickerProviderStateMixin {
  late final _timeline = FirstRecordInviteTimeline(widget.slide);
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: _timeline.total,
  )..addStatusListener(_revealChanged);

  late final _picture = _during(
    Duration.zero,
    FirstRecordInviteTimeline.pictureFade,
    Curves.easeOut,
  );
  late final _scan = _during(
    FirstRecordInviteTimeline.pictureFade,
    FirstRecordInviteTimeline.scan,
    Curves.easeInOut,
  );
  late final _rowLands = <Animation<double>>[
    for (var row = 0; row < widget.slide.rows.length; row++)
      _during(
        _timeline.rowStart(row),
        FirstRecordInviteTimeline.rowLands,
        Curves.easeOut,
      ),
  ];
  late final _checkPops = <Animation<double>>[
    for (var row = 0; row < widget.slide.rows.length; row++)
      _during(
        _timeline.rowStart(row) + FirstRecordInviteTimeline.rowLands,
        FirstRecordInviteTimeline.checkPops,
        Curves.easeOutBack,
      ),
  ];

  /// From 0 to 1 over the [length] of the sequence that starts at [from].
  Animation<double> _during(Duration from, Duration length, Curve curve) =>
      _reveal.drive(
        CurveTween(curve: _timeline.part(from, length, curve: curve)),
      );

  @override
  void initState() {
    super.initState();
    if (widget.still) {
      _reveal.value = 1;
    } else if (widget.run > 0) {
      _reveal.forward();
    }
  }

  @override
  void didUpdateWidget(FirstRecordInviteSlideView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.still) {
      if (_reveal.value != 1) _reveal.value = 1;
    } else if (widget.run != oldWidget.run) {
      _reveal.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  void _revealChanged(AnimationStatus status) {
    if (status == AnimationStatus.completed && !widget.still) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final slide = widget.slide;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // A picture alone stands in the middle of the room the other
        // slide's rows take.
        if (slide.rows.isEmpty) const Spacer(),
        Center(
          child: FadeTransition(
            key: ValueKey<String>(
              'first-record-invite-picture-${widget.index}',
            ),
            opacity: _picture,
            child: _Picture(
              slide: slide,
              width: widget.pictureWidth,
              scan: _scan,
            ),
          ),
        ),
        if (slide.rows.isNotEmpty) const SizedBox(height: AppSpacing.xl),
        for (var row = 0; row < slide.rows.length; row++) ...<Widget>[
          if (row > 0) const SizedBox(height: AppSpacing.sm),
          _Row(
            key: ValueKey<String>(
              'first-record-invite-row-${widget.index}-$row',
            ),
            label: slide.rows[row].label,
            value: slide.rows[row].value,
            lands: _rowLands[row],
            checkPops: _checkPops[row],
          ),
        ],
        // The headline at the foot, level with the other slide's.
        const Spacer(),
        const SizedBox(height: AppSpacing.xxl),
        // One line on every phone: a narrow one draws it smaller.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            slide.headline,
            maxLines: 1,
            style: AppTextStyles.sectionTitle,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        KeptText(
          slide.description,
          textAlign: TextAlign.center,
          style: AppTextStyles.detail,
        ),
      ],
    );
  }
}

/// The slide's picture: the card's paper in its rounded corners, or the
/// bottle inside the camera's corner brackets.
class _Picture extends StatelessWidget {
  const _Picture({
    required this.slide,
    required this.width,
    required this.scan,
  });

  /// The bottle's box; the card's box is the card screen's own shape,
  /// taller, standing where the other slide has its rows.
  static const _aspectRatio = 999 / 828;
  static const _cardAspectRatio = 720 / 928;

  /// The brackets' frame, upright like the bottle it holds.
  static const _frameAspectRatio = 0.9;

  final FirstRecordInviteSlide slide;
  final double width;
  final Animation<double> scan;

  /// How far the fanned pages turn from upright, about their feet.
  static const _frontTurn = -5 * math.pi / 180;
  static const _backTurn = 6 * math.pi / 180;

  /// The fanned pages' width against the picture's; their turn takes the
  /// rest.
  static const _fanShare = 0.9;

  @override
  Widget build(BuildContext context) {
    final behind = slide.behind;
    if (behind != null) return _fan(behind);
    final image = Image.asset(
      slide.picture,
      fit: slide.scanned ? BoxFit.contain : BoxFit.cover,
      alignment: Alignment.topCenter,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
    if (!slide.scanned) {
      return Container(
        width: width,
        height: width / _cardAspectRatio,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.largeCard),
        ),
        child: image,
      );
    }
    // The label shot sits on the
    // paper, the brand's corner brackets round the bottle, and more shots
    // peeking out at the top right, as photos taken one after another
    // stack up.
    return CustomPaint(
      key: const ValueKey<String>('first-record-invite-shots'),
      painter: const _ShotsPainter(),
      child: SizedBox(
        width: width,
        height: width / _aspectRatio,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Center(
            child: AspectRatio(
              aspectRatio: _frameAspectRatio,
              child: CustomPaint(
                foregroundPainter: _ViewfinderPainter(scan),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.s14),
                  child: image,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The picture with the [behind] page under it, the two spread like
  /// cards held in a hand.
  Widget _fan(String behind) {
    final pageWidth = width * _fanShare;
    final pageHeight = pageWidth / _cardAspectRatio;
    final shift = pageWidth * 0.1;
    Widget page(String asset, double dx, double turn) => Transform(
      alignment: Alignment.bottomCenter,
      transform: Matrix4.translationValues(dx, 0, 0)..rotateZ(turn),
      child: Container(
        width: pageWidth,
        height: pageHeight,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.largeCard),
          border: Border.all(color: AppColors.borderStrong),
        ),
        child: Image.asset(
          asset,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
        ),
      ),
    );
    return SizedBox(
      width: width,
      // Room for the turned pages' lower corners.
      height: pageHeight + AppSpacing.lg,
      child: Stack(
        alignment: Alignment.topCenter,
        clipBehavior: Clip.none,
        children: <Widget>[
          page(behind, shift, _backTurn),
          page(slide.picture, -shift, _frontTurn),
        ],
      ),
    );
  }
}

/// The corner brackets round a camera's frame, and the line
/// that reads the label from the top of the frame to its foot while [scan]
/// runs.
class _ViewfinderPainter extends CustomPainter {
  _ViewfinderPainter(this.scan) : super(repaint: scan);

  static const _stroke = 3.0;
  static const _trail = AppSpacing.xxxl;

  final Animation<double> scan;

  @override
  void paint(Canvas canvas, Size size) {
    const ScanCornersPainter().paint(canvas, size);

    final at = scan.value;
    if (at <= 0 || at >= 1) return;
    final y = size.height * at;
    final lit = Rect.fromLTRB(0, math.max(0, y - _trail), size.width, y);
    canvas
      ..drawRect(
        lit,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              AppColors.actionPrimary.withValues(alpha: 0),
              AppColors.actionPrimary.withValues(alpha: 0.22),
            ],
          ).createShader(lit),
      )
      ..drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = AppColors.actionPrimary
          ..strokeWidth = _stroke / 2
          ..strokeCap = StrokeCap.round,
      );
  }

  @override
  bool shouldRepaint(_ViewfinderPainter old) => old.scan != scan;
}

/// The label shot's frame and the two shots under it: the front one a thin
/// grey-brown line on the paper, the ones
/// under it peeking out at the top right in the scene's shades, each drawn
/// only where nothing in front of it stands.
class _ShotsPainter extends CustomPainter {
  const _ShotsPainter();

  /// How far each shot under the front one stands up and to the right,
  /// nearest first, and its shade.
  static const _under = <(double, Color)>[
    (AppSpacing.s6, AppColors.surfaceCard),
    (AppSpacing.md, AppColors.surfaceMuted),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    RRect shot(double shift) => RRect.fromRectAndRadius(
      (Offset.zero & size).shift(Offset(shift, -shift)),
      const Radius.circular(AppRadii.largeCard),
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final front = shot(0);
    var covered = Path()..addRRect(front);
    for (final (shift, shade) in _under) {
      final under = shot(shift);
      final outline = Path()..addRRect(under.inflate(1));
      canvas
        ..save()
        ..clipPath(Path.combine(PathOperation.difference, outline, covered))
        ..drawRRect(under, Paint()..color = shade)
        ..drawRRect(under, line..color = AppColors.borderStrong)
        ..restore();
      covered = Path.combine(
        PathOperation.union,
        covered,
        Path()..addRRect(under),
      );
    }
    canvas.drawRRect(
      front.deflate(.5),
      line..color = AppColors.illustrationLine,
    );
  }

  @override
  bool shouldRepaint(_ShotsPainter oldDelegate) => false;
}

/// One thing read from the picture: its small grey name, what was read,
/// and the check that pops in once the row has landed.
class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.value,
    required this.lands,
    required this.checkPops,
    super.key,
  });

  /// The longest name, 다음 한 잔, in letters: every row's value starts at
  /// the same place.
  static const _labelLetters = 5;

  static final _rise = Tween<Offset>(
    begin: const Offset(0, 0.3),
    end: Offset.zero,
  );

  final String label;
  final String value;
  final Animation<double> lands;
  final Animation<double> checkPops;

  @override
  Widget build(BuildContext context) {
    const labelStyle = AppTextStyles.labelSmall;
    final labelWidth =
        MediaQuery.textScalerOf(context).scale(labelStyle.fontSize!) *
        _labelLetters;
    return FadeTransition(
      opacity: lands,
      child: SlideTransition(
        position: _rise.animate(lands),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          // On the paper, held by the scan card's thin line.
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.chip),
            border: Border.all(color: AppColors.illustrationLine),
          ),
          child: Row(
            children: <Widget>[
              SizedBox(
                width: labelWidth,
                child: Text(
                  label,
                  maxLines: 1,
                  style: labelStyle.copyWith(color: AppColors.textTertiary),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              // Kept whole on one line: a narrow phone draws it smaller.
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: AppTextStyles.itemTitle,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              ScaleTransition(scale: checkPops, child: const _Check()),
            ],
          ),
        ),
      ),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check();

  @override
  Widget build(BuildContext context) => Container(
    width: AppSizes.iconMd,
    height: AppSizes.iconMd,
    decoration: const BoxDecoration(
      color: AppColors.preferencePrimary,
      shape: BoxShape.circle,
    ),
    child: const Center(
      child: AppIcon(
        AppIconAsset.checkMark,
        size: AppSizes.iconXs,
        color: AppColors.textOnPrimary,
      ),
    ),
  );
}

/// The four corners of a viewfinder, in the brand colour, drawn over the
/// invite's label shot.
class ScanCornersPainter extends CustomPainter {
  const ScanCornersPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const arm = AppSpacing.xl;
    final paint = Paint()
      ..color = AppColors.actionPrimary
      ..strokeWidth = AppSpacing.xs - 1
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final w = size.width;
    final h = size.height;
    for (final (corner, dx, dy) in <(Offset, double, double)>[
      (Offset.zero, 1, 1),
      (Offset(w, 0), -1, 1),
      (Offset(0, h), 1, -1),
      (Offset(w, h), -1, -1),
    ]) {
      canvas
        ..drawLine(corner, corner + Offset(arm * dx, 0), paint)
        ..drawLine(corner, corner + Offset(0, arm * dy), paint);
    }
  }

  @override
  bool shouldRepaint(ScanCornersPainter oldDelegate) => false;
}
