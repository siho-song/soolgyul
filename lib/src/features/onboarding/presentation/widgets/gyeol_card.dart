import 'package:flutter/material.dart';

import '../../../../design/app_tokens.dart';
import '../../../../design/app_typography.dart';
import '../../../../widgets/kept_text.dart';

/// The pictures of 결이 looking over a card's edge.
enum GyeolPose {
  /// Smelling, paws on the card.
  sniff('gyeol_sniff'),

  /// Licking its lips.
  yum('gyeol_yum'),

  /// Tasting what stays.
  savor('gyeol_savor'),

  /// Sorry; stands behind the card.
  frown('gyeol_frown');

  const GyeolPose(this._file);

  final String _file;

  String get asset => 'assets/mascot/$_file.webp';
}

/// A white card 결이 brings: it looks over the upper right edge, says
/// [heading], and [child] stands under it. The card slides up into its
/// place once, or simply stands there where motion is reduced.
class GyeolCard extends StatelessWidget {
  const GyeolCard({
    required this.pose,
    required this.heading,
    required this.child,
    super.key,
  });

  final GyeolPose pose;
  final String heading;
  final Widget child;

  static const _width = 64.0;
  static const _above = 37.0;
  static const _behindWidth = 60.0;
  static const _behindAbove = 46.0;
  static const _slide = 34.0;

  @override
  Widget build(BuildContext context) {
    final behind = pose == GyeolPose.frown;
    final gyeol = Positioned(
      right: AppSpacing.xl,
      top: behind ? -_behindAbove : -_above,
      child: IgnorePointer(
        child: Image.asset(
          pose.asset,
          width: behind ? _behindWidth : _width,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
        ),
      ),
    );
    final card = Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.s14,
        AppSpacing.md,
        AppSpacing.md,
      ),
      decoration: questionCardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: KeptText(heading, style: AppTextStyles.questionCardTitle),
          ),
          const SizedBox(height: AppSpacing.sm),
          child,
        ],
      ),
    );
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppDurations.enter,
      curve: Curves.easeOutCubic,
      builder: (context, shown, child) => Opacity(
        opacity: shown,
        child: Transform.translate(
          offset: Offset(0, _slide * (1 - shown)),
          child: child,
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[if (behind) gyeol, card, if (!behind) gyeol],
      ),
    );
  }
}

/// The face of a question's white card.
final questionCardDecoration = BoxDecoration(
  color: AppQuestionColors.card,
  borderRadius: BorderRadius.circular(AppRadii.card),
  border: Border.all(color: AppQuestionColors.cardEdge),
  boxShadow: const <BoxShadow>[
    BoxShadow(
      color: AppQuestionColors.cardShadow,
      blurRadius: 16,
      offset: Offset(0, 4),
    ),
  ],
);
