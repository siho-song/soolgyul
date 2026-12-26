import 'package:flutter/material.dart';

import '../../../../core/catalog/drink_type.dart';
import '../../../../core/format/dates.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_icon_button.dart';
import '../../../../widgets/app_sheet.dart';
import '../../../../widgets/kept_text.dart';
import '../../../recording/presentation/widgets/drink_result_photo.dart';
import '../../data/my_taste_gateway.dart';
import '../../data/my_taste_words.dart';
import 'taste_kind_picture.dart';

/// Opens 취향이 바뀐 순간: the nicknames the member has had of a 주종, newest
/// first, each with the bottle it began with. [photoUrl] says where a
/// bottle's photo is read.
Future<void> showTasteMoments(
  BuildContext context, {
  required DrinkType kind,
  required List<TasteMoment> moments,
  required String? Function(String? reference) photoUrl,
}) => showAppSheet<void>(
  context: context,
  onCanvas: true,
  builder: (_) =>
      _TasteMoments(kind: kind, moments: moments, photoUrl: photoUrl),
);

class _TasteMoments extends StatelessWidget {
  const _TasteMoments({
    required this.kind,
    required this.moments,
    required this.photoUrl,
  });

  final DrinkType kind;
  final List<TasteMoment> moments;
  final String? Function(String? reference) photoUrl;

  /// From this many on, only the nickname now is told in full.
  static const _many = 4;

  /// The most of the screen the sheet takes, its handle included.
  static const _tallest = .8;
  static const _fade = 48.0;

  @override
  Widget build(BuildContext context) {
    final many = moments.length >= _many;
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    final list = ListView.builder(
      shrinkWrap: true,
      padding: EdgeInsets.fromLTRB(
        AppSpacing.socialX,
        AppSpacing.sm,
        AppSpacing.socialX,
        // The last row stops above the fade.
        (many ? _fade : AppSpacing.xxl) + bottom,
      ),
      itemCount: moments.length,
      itemBuilder: (context, index) => _Moment(
        moment: moments[index],
        kind: kind,
        photoUrl: photoUrl(moments[index].photoUrl),
        now: index == 0,
        last: index == moments.length - 1,
        short: many && index > 0,
      ),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight:
            MediaQuery.sizeOf(context).height * _tallest -
            kMinInteractiveDimension,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.socialX,
              right: AppSpacing.s10,
            ),
            child: Row(
              children: <Widget>[
                const Expanded(
                  child: Text(
                    MyTasteWords.moments,
                    style: AppTextStyles.tabTitle,
                  ),
                ),
                AppIconButton(
                  key: const ValueKey<String>('taste-moments-close'),
                  icon: AppIconAsset.close,
                  tooltip: '닫기',
                  tone: AppIconButtonTone.neutral,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Flexible(
            child: many ? _FadingEnd(height: _fade, child: list) : list,
          ),
        ],
      ),
    );
  }
}

/// A list whose lower end fades, so that it is seen to go on.
class _FadingEnd extends StatelessWidget {
  const _FadingEnd({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (bounds) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: const <Color>[Colors.black, Colors.black, Colors.transparent],
      stops: <double>[0, 1 - (height / bounds.height).clamp(0, 1), 1],
    ).createShader(bounds),
    child: child,
  );
}

class _Moment extends StatelessWidget {
  const _Moment({
    required this.moment,
    required this.kind,
    required this.photoUrl,
    required this.now,
    required this.last,
    required this.short,
  });

  final TasteMoment moment;
  final DrinkType kind;
  final String? photoUrl;
  final bool now;
  final bool last;

  /// Only the nickname and the day it began, with a smaller photo.
  final bool short;

  /// Room the photos take, so that a small one stands under a large one.
  static const _photoColumn = 60.0;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          width: _photoColumn,
          child: Column(
            children: <Widget>[
              _BottlePhoto(
                url: photoUrl,
                kind: kind,
                size: short ? const Size(48, 60) : const Size(60, 76),
                past: !now,
              ),
              if (!last)
                const Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
                    child: VerticalDivider(
                      thickness: 2,
                      color: AppQuestionColors.chipEdge,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.s14),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              bottom: last ? 0 : (short ? AppSpacing.xl : AppSpacing.xxl),
            ),
            child: _words(),
          ),
        ),
      ],
    ),
  );

  Widget _words() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Row(
        children: <Widget>[
          if (now) ...<Widget>[
            const _Now(),
            const SizedBox(width: AppSpacing.s6),
          ],
          Text(
            formatDotDate(moment.recordedAt.toLocal()),
            style: AppTextStyles.tasteSmall,
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.xxs),
      KeptText(
        moment.nickname,
        style: now
            ? AppTextStyles.tasteMoment
            : AppTextStyles.tasteMoment.copyWith(fontWeight: FontWeight.w600),
      ),
      KeptText(
        moment.note,
        style: short ? AppTextStyles.tasteSmall : AppTextStyles.tasteLine,
      ),
      if (!short && moment.changes.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Wrap(
            spacing: AppSpacing.s6,
            runSpacing: AppSpacing.s6,
            children: <Widget>[
              for (final change in moment.changes) _Change(change),
            ],
          ),
        ),
    ],
  );
}

class _Now extends StatelessWidget {
  const _Now();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const ShapeDecoration(
      color: AppColors.actionPrimary,
      shape: StadiumBorder(),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: Text(
        MyTasteWords.now,
        style: AppTextStyles.tasteSmall.copyWith(
          fontWeight: FontWeight.w700,
          color: AppColors.textOnPrimary,
        ),
      ),
    ),
  );
}

class _Change extends StatelessWidget {
  const _Change(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const ShapeDecoration(
      color: AppColors.selectedSoft,
      shape: StadiumBorder(),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: Text(
        text,
        style: AppTextStyles.tasteSmall.copyWith(
          fontWeight: FontWeight.w600,
          color: AppColors.actionPrimary,
        ),
      ),
    ),
  );
}

/// The bottle a nickname began with on its 주종's colour, or the 주종's
/// picture where the catalog has no photo of it.
class _BottlePhoto extends StatelessWidget {
  const _BottlePhoto({
    required this.url,
    required this.kind,
    required this.size,
    required this.past,
  });

  final String? url;
  final DrinkType kind;
  final Size size;
  final bool past;

  static const _past = .82;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(AppRadii.listPhoto),
    child: Container(
      width: size.width,
      height: size.height,
      color: kind.ground,
      padding: const EdgeInsets.all(AppSpacing.s6),
      child: Opacity(
        opacity: past ? _past : 1,
        child: switch (url) {
          final url? => Image(
            image: DrinkResultPhoto.imageFor(
              url,
              pixelRatio: MediaQuery.devicePixelRatioOf(context),
              size: size.height,
            ),
            fit: BoxFit.contain,
            // A photo on white takes the ground's colour: no box shows.
            color: kind.ground,
            colorBlendMode: BlendMode.modulate,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => _picture(),
          ),
          null => _picture(),
        },
      ),
    ),
  );

  Widget _picture() => Center(
    child: TasteKindPicture(kind: kind, size: size.width * .6),
  );
}
