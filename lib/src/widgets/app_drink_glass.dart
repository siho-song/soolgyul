import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// A small round glass holding a drink of [color], with [legs] of it down
/// the wall: none, a thin line of them, or thick ones.
///
/// ```dart
/// AppDrinkGlass(color: Color(0xFFBA7F33))                          // amber
/// AppDrinkGlass(color: liquid, legs: DrinkLegs.thick, height: 40)
/// ```
class AppDrinkGlass extends StatelessWidget {
  const AppDrinkGlass({
    this.color = amber,
    this.legs = DrinkLegs.none,
    this.height = 40,
    super.key,
  });

  /// The drink shown where none is chosen.
  static const amber = Color(0xFFBA7F33);

  final Color color;
  final DrinkLegs legs;
  final double height;

  static const _view = Size(101, 140);

  static const _body =
      'M16.500 10.500C12 40 2 62 2 88C2 108 14 126 26 132'
      'Q36 137.500 50.500 137.500Q65 137.500 75 132C87 126 99 108 99 88'
      'C99 62 89 40 84.500 10.500';
  static const _thinLegs =
      'M14 44C20 44 21 49 21 54C21 58 19 60 19.500 64'
      'C20 71 29.500 71 30 63.500C30.200 60 28.500 58 29.500 54.500'
      'C31 49 36 48.500 40 51.500C46 57 54 57 59 52'
      'C64 47.500 68.500 50 69 56C69.200 59 68 61 68.500 64.500'
      'C69.500 71 79 71 79.500 63.500C79.700 60 77.500 57 78 53.500'
      'C78.700 47.500 81 44 86.500 44';
  static const _thickLegs =
      'M11.500 47C17 47 20.500 50 20.500 57C20.500 64 18 68 18.500 75'
      'C19 83.500 29.500 83.500 30 75C30.300 69 28 64 28.500 59.500'
      'C29.300 52.500 35.500 52 40 56C45.500 62.500 51 62.500 56 56'
      'C60.500 51.500 66 54 66 61C66 67 64 70 64.300 76'
      'C64.700 85.500 76 85.500 76.300 76C76.500 69 73.500 64 74 58'
      'C74.500 51 78 48.500 80.500 52C83 57 87 56.500 89 46.500';

  static String _hex(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  /// The drink's colour, [percent] of it, the rest a deep brown.
  String _deep(int percent) =>
      _hex(Color.lerp(const Color(0xFF2A1408), color, percent / 100)!);

  /// The drink's colour, [percent] of it, the rest white.
  String _pale(int percent) =>
      _hex(Color.lerp(const Color(0xFFFFFFFF), color, percent / 100)!);

  String get _legsDrawing => switch (legs) {
    DrinkLegs.none => '',
    DrinkLegs.thin =>
      '<path d="$_thinLegs" stroke="${_deep(80)}" stroke-width="2.3"/>'
          '<path d="M22.5 62Q23 67 25.5 66M72 62Q72.5 67 75 66" '
          'stroke="#fff" stroke-width="2.2" opacity=".85"/>',
    DrinkLegs.thick =>
      '<path d="M12.5 37C21 45 30 43 40 40.5C52 38 62 46 72 43.5C80 41 84 39 '
          '87.5 36.5L89 46.5C87 56.5 83 57 80.5 52C78 48.5 74.5 51 74 58C73.5 '
          '64 76.5 69 76.3 76C76 85.5 64.7 85.5 64.3 76C64 70 66 67 66 61C66 '
          '54 60.5 51.5 56 56C51 62.5 45.5 62.5 40 56C35.5 52 29.3 52.5 28.5 '
          '59.5C28 64 30.3 69 30 75C29.5 83.5 19 83.5 18.5 75C18 68 20.5 64 '
          '20.5 57C20.5 50 17 47 11.5 47Z" fill="${_pale(72)}"/>'
          '<path d="$_thickLegs" stroke="${_deep(76)}" stroke-width="2.3"/>'
          '<path d="M67.5 91C69 97 64 101 64.3 106C64.7 112.5 74 112.5 74.3 '
          '106C74.5 101 70.5 97 72.5 91" fill="${_pale(78)}" '
          'stroke="${_deep(70)}" stroke-width="1.8"/>'
          '<path d="M22 73Q22.5 78.5 25.5 77M68 74Q68.5 80 71.5 78.5" '
          'stroke="#fff" stroke-width="2.2" opacity=".7"/>',
  };

  String get _drawing =>
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 101 140" '
      'fill="none" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="${_body}Z" fill="#f4f0e9"/>'
      '<ellipse cx="50.5" cy="10.5" rx="34" ry="8.4" fill="#efeae1"/>'
      '<path d="M28 129Q50 134 73 129Q66 135 50.5 135Q35 135 28 129Z" '
      'fill="#fff" opacity=".9"/>'
      '<path d="M6.7 82C6 104 22 124.5 50 124.5C78 124.5 94 104 93.3 82Z" '
      'fill="${legs == DrinkLegs.thick ? _deep(90) : _hex(color)}"/>'
      '<path d="M80 87C80 102 74 114 62 123.5C82 119 94 102 93.3 82Q88 86 '
      '80 87Z" fill="${_deep(82)}" opacity=".45"/>'
      '<path d="M29 119.5Q32 115 50 115Q68 115 71 119.5" '
      'stroke="${_deep(72)}" stroke-width="1.3" opacity=".6"/>'
      '<ellipse cx="50" cy="82" rx="43.3" ry="9.7" fill="${_pale(80)}" '
      'stroke="${_deep(74)}" stroke-width="1.7"/>'
      '<path d="M21 79Q34 75.5 50 77Q34 78 23 82Z" fill="#fff" '
      'opacity=".4"/>'
      '$_legsDrawing'
      '<path d="M26 26Q30 20 34 24C32 45 24 60 23 84C23 98 26 106 30 113Q25 '
      '115 22 110C14 98 13 88 14 78C15 62 23 45 26 26Z" fill="#fff" '
      'opacity=".42"/>'
      '<path d="M70 21L81 18C86 45 95 62 95 84Q89 88 81 88C82 62 74 45 70 '
      '21Z" fill="#a48c78" opacity=".13"/>'
      '<path d="$_body" stroke="#4a3126" stroke-width="3.2"/>'
      '<ellipse cx="50.5" cy="10.5" rx="34" ry="8.4" stroke="#4a3126" '
      'stroke-width="3"/>'
      '</svg>';

  @override
  Widget build(BuildContext context) => SvgPicture.string(
    _drawing,
    width: height * _view.width / _view.height,
    height: height,
    excludeFromSemantics: true,
  );
}

/// How a drink runs down the glass.
enum DrinkLegs { none, thin, thick }
