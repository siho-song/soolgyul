import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// A record's rating drawn as stars: yellow with a dark outline, a half one
/// split down its middle, an empty one pale. It only shows the rating.
class AppStarRating extends StatelessWidget {
  const AppStarRating({
    required this.rating,
    this.count = 5,
    this.size = 18,
    this.gap = 2.5,
    super.key,
  });

  /// One full star, for a row that writes the number beside it.
  const AppStarRating.single({this.size = 15, super.key})
    : rating = 1,
      count = 1,
      gap = 0;

  /// 0 to [count], in halves.
  final double rating;
  final int count;
  final double size;
  final double gap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: count == 1 ? null : '별점 ${ratingLabel(rating)}',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 1; i <= count; i++) ...<Widget>[
          if (i > 1) SizedBox(width: gap),
          AppStar(
            fill: rating >= i
                ? AppStarFill.full
                : rating >= i - .5
                ? AppStarFill.half
                : AppStarFill.empty,
            size: size,
          ),
        ],
      ],
    ),
  );

  /// 4 as "4", 3.5 as "3.5".
  static String ratingLabel(double rating) => rating == rating.roundToDouble()
      ? rating.toStringAsFixed(0)
      : rating.toStringAsFixed(1);
}

enum AppStarFill { empty, half, full }

/// One star of [AppStarRating], for a field where each is tapped by itself.
class AppStar extends StatelessWidget {
  const AppStar({required this.fill, this.size = 18, super.key});

  final AppStarFill fill;
  final double size;

  static const _path =
      'M12 3L14.06 7.69Q14.5 8.7 15.59 8.86L21.4 9.7L18.20 13.55Q17.5 14.4 '
      '17.57 15.50L17.9 21.1L12.99 18.77Q12 18.3 11.01 18.77L6.1 21.1L6.43 '
      '15.50Q6.5 14.4 5.80 13.55L2.6 9.7L8.41 8.86Q9.5 8.7 9.94 7.69Z';
  static const _shine =
      '<path d="M4.9 10.3L8.3 9.75M10.3 7.8L11.3 5.3" stroke="#fbeecb" '
      'stroke-width=".95" stroke-linecap="round" fill="none"/>';

  static String _body(String colour, [String clip = '']) =>
      '<path d="$_path" fill="$colour" stroke="$colour" stroke-width="1.2" '
      'stroke-linejoin="round" $clip/>';

  static String _star(String line, String body) =>
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
      '<defs><clipPath id="h"><path d="M0 0H12V24H0Z"/></clipPath></defs>'
      '<path d="$_path" fill="$line" stroke="$line" stroke-width="3.3" '
      'stroke-linejoin="round"/>$body</svg>';

  static final _drawings = <AppStarFill, String>{
    AppStarFill.full: _star('#4a342a', _body('#e8c670') + _shine),
    AppStarFill.half: _star(
      '#4a342a',
      '${_body('#efeee6')}${_body('#e8c670', 'clip-path="url(#h)"')}$_shine'
          '<path d="M12 2.2V19" stroke="#4a342a" stroke-width="1"/>',
    ),
    AppStarFill.empty: _star('#c9beb2', _body('#f1ece6')),
  };

  @override
  Widget build(BuildContext context) => SvgPicture.string(
    _drawings[fill]!,
    width: size,
    height: size,
    excludeFromSemantics: true,
  );
}
