import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/catalog/drink_type.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/start_flow_tokens.dart';
import '../../../../widgets/app_button.dart';
import '../../../../widgets/app_sheet.dart';
import '../../../../widgets/kept_text.dart';

/// Celebrates a new member's first record, of a [kind] of drink, once the
/// tour has ended: over the 기록 tab, which 완료하기 leaves them on.
Future<void> showFirstRecordSheet(
  BuildContext context, {
  required DrinkType kind,
  required String nickname,
}) => showAppSheet<void>(
  context: context,
  builder: (sheet) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      key: const ValueKey<String>('first-record-sheet'),
      padding: appSheetPadding(sheet),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _Celebration(kind),
          const SizedBox(height: AppSpacing.xl),
          const KeptText(
            '첫 번째 기록 완료!',
            textAlign: TextAlign.center,
            style: StartFlow.doneLine,
          ),
          const SizedBox(height: AppSpacing.xxl),
          KeptText(
            '${nickname.isEmpty ? '나의' : '$nickname님의'} 술결,\n이제 시작이에요',
            textAlign: TextAlign.center,
            style: StartFlow.cardHeadline,
          ),
          const SizedBox(height: AppSpacing.xxl),
          const KeptText(
            '한 병씩 쌓일수록\n더 잘 맞는 술을 찾아 드릴게요',
            textAlign: TextAlign.center,
            style: StartFlow.lead,
          ),
          const SizedBox(height: AppSpacing.xxl),
          AppButton(
            key: const ValueKey<String>('first-record-done'),
            label: '완료하기',
            size: AppButtonSize.sheet,
            onPressed: () => Navigator.of(sheet).pop(),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    ),
  ),
);

/// 결이 with a glass behind a board of ten places, the first filled with
/// the [kind] just recorded.
class _Celebration extends StatelessWidget {
  const _Celebration(this.kind);

  final DrinkType kind;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: StartFlow.doneHeight,
      child: Stack(
        alignment: Alignment.topCenter,
        children: <Widget>[
          const Positioned.fill(
            child: CustomPaint(painter: _ConfettiPainter()),
          ),
          Positioned(
            top: StartFlow.doneMascotTop,
            child: Image.asset(
              'assets/mascot/gyeol_glass.webp',
              height: StartFlow.doneMascot,
              filterQuality: FilterQuality.medium,
            ),
          ),
          Align(alignment: Alignment.bottomCenter, child: _Board(kind)),
        ],
      ),
    ),
  );
}

class _Board extends StatelessWidget {
  const _Board(this.kind);

  final DrinkType kind;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: StartFlow.doneBoard,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: StartFlow.doneBoardGround,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: StartFlow.cardEdge),
        boxShadow: AppShadows.card,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _row(filled: true),
            const SizedBox(height: AppSpacing.s10),
            _row(filled: false),
          ],
        ),
      ),
    ),
  );

  Widget _row({required bool filled}) => Row(
    children: <Widget>[
      for (var i = 0; i < StartFlow.donePlaces; i++) ...<Widget>[
        if (i > 0) const SizedBox(width: AppSpacing.s10),
        Expanded(child: _place(filled: filled && i == 0)),
      ],
    ],
  );

  Widget _place({required bool filled}) => AspectRatio(
    aspectRatio: 1,
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? StartFlow.doneFilled : StartFlow.donePlace,
        border: filled
            ? Border.all(
                color: AppColors.actionPrimary,
                width: StartFlow.doneRing,
                strokeAlign: BorderSide.strokeAlignOutside,
              )
            : null,
      ),
      child: filled
          ? Center(
              child: Image.asset(
                'assets/icons/drinks/${_picture(kind)}.webp',
                width: StartFlow.donePicture.width,
                height: StartFlow.donePicture.height,
                filterQuality: FilterQuality.medium,
              ),
            )
          : null,
    ),
  );

  static String _picture(DrinkType kind) => switch (kind) {
    DrinkType.wine => 'wine',
    DrinkType.whisky => 'whisky',
    DrinkType.sake => 'sake',
    DrinkType.koreanTraditional => 'traditional',
  };
}

class _ConfettiPainter extends CustomPainter {
  const _ConfettiPainter();

  @override
  void paint(Canvas canvas, Size size) {
    for (final (place, piece, turn, color) in StartFlow.confetti) {
      canvas
        ..save()
        ..translate(size.width / 2 + place.dx, place.dy)
        ..rotate(turn * math.pi / 180)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Offset.zero & piece,
            const Radius.circular(AppSpacing.xxs),
          ),
          Paint()..color = color,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) => false;
}
