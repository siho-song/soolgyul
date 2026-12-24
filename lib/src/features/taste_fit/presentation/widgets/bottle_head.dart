import 'package:flutter/material.dart';

import '../../../../core/format/korean_wrap.dart';
import '../../../../design/app_tokens.dart';
import '../../../../design/bottle_page.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/app_network_image.dart';
import '../../../../widgets/drink_photo_placeholder.dart';
import '../../../../widgets/kept_text.dart';
import '../../../catalog/data/catalog_drink.dart';

/// The top of a bottle's page: its photo at the left; its names, its kind
/// and its strength beside it.
class BottleHead extends StatelessWidget {
  const BottleHead({required this.drink, super.key});

  final CatalogDrink drink;

  @override
  Widget build(BuildContext context) {
    final kind = <String>[
      ?drink.category.type?.label,
      ?drink.styleLabel,
    ].join(' · ');
    return Row(
      children: <Widget>[
        _Photo(url: drink.photoUrl),
        const SizedBox(width: AppSpacing.lg),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _Names(name: drink.displayName, nameEn: drink.nameEn),
              if (kind.isNotEmpty) ...<Widget>[
                const SizedBox(height: AppSpacing.xs),
                KeptText(kind, style: BottlePage.kind),
              ],
              if (drink.abvLabel case final abv?) ...<Widget>[
                const SizedBox(height: AppSpacing.xs),
                // As a label prints it, small and spaced.
                Text('ALC. $abv VOL', style: BottlePage.strength),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The bottle on a beige tile; without a photo the placeholder drawing
/// stands there.
class _Photo extends StatelessWidget {
  const _Photo({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    const placeholder = DrinkPhotoPlaceholder();
    return Container(
      width: BottlePage.photoWidth,
      height: BottlePage.photoHeight,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: BottlePage.photoGround,
        borderRadius: BorderRadius.circular(AppRadii.listPhoto),
        boxShadow: AppShadows.card,
      ),
      child: url == null
          ? placeholder
          : Image(
              image: networkImageProvider(url!),
              fit: BoxFit.contain,
              // A photo on white takes the tile's colour, so no box shows.
              color: BottlePage.photoGround,
              colorBlendMode: BlendMode.modulate,
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
  }
}

/// The bottle's name over its English one, two lines each. A name too long
/// for its lines is written smaller, and one still too long is cut with a
/// mark after it: pressed, both names are written out in place.
class _Names extends StatefulWidget {
  const _Names({required this.name, required this.nameEn});

  final String name;
  final String? nameEn;

  @override
  State<_Names> createState() => _NamesState();
}

class _NamesState extends State<_Names> {
  static const _lines = 2;

  bool _open = false;

  /// Whether [span] takes more than [lines] lines of [width].
  bool _runsOver(InlineSpan span, double width, {int lines = _lines}) {
    final painter = TextPainter(
      text: TextSpan(
        style: DefaultTextStyle.of(context).style,
        children: <InlineSpan>[span],
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: lines,
    );
    var marks = 0;
    span.visitChildren((part) {
      if (part is WidgetSpan) marks++;
      return true;
    });
    painter
      ..setPlaceholderDimensions(<PlaceholderDimensions>[
        for (var i = 0; i < marks; i++)
          PlaceholderDimensions(
            size: Size.square(_markSize),
            alignment: PlaceholderAlignment.middle,
          ),
      ])
      ..layout(maxWidth: width);
    final over = painter.didExceedMaxLines;
    painter.dispose();
    return over;
  }

  double get _markSize =>
      MediaQuery.textScalerOf(context).scale(BottlePage.unfold);

  /// [text] with the mark after it.
  InlineSpan _marked(String text, TextStyle style) => TextSpan(
    style: style,
    children: <InlineSpan>[
      TextSpan(text: '${keepWords(text)}\u00A0'),
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: _UnfoldMark(open: _open),
      ),
    ],
  );

  /// As much of the name as fits its lines with the mark after it.
  InlineSpan _cut(TextStyle style, double width) {
    final whole = _marked(widget.name, style);
    if (!_runsOver(whole, width)) return whole;
    final letters = widget.name.characters;
    for (var length = letters.length - 1; length > 0; length--) {
      final cut = _marked('${letters.take(length).string.trimRight()}…', style);
      if (!_runsOver(cut, width)) return cut;
    }
    return whole;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      bool over(String text, TextStyle style, {int lines = _lines}) =>
          _runsOver(
            TextSpan(text: keepWords(text), style: style),
            width,
            lines: lines,
          );
      final style = over(widget.name, BottlePage.name)
          ? BottlePage.longName
          : BottlePage.name;
      final nameCut = over(widget.name, style);
      final nameEn = widget.nameEn;
      final enLines = nameCut ? 1 : _lines;
      final folds =
          nameCut ||
          (nameEn != null && over(nameEn, BottlePage.nameEn, lines: enLines));
      final names = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (folds)
            Text.rich(
              _open ? _marked(widget.name, style) : _cut(style, width),
              semanticsLabel: widget.name,
            )
          else
            KeptText(widget.name, style: style),
          if (nameEn != null) ...<Widget>[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              nameEn,
              maxLines: _open ? null : enLines,
              overflow: _open ? null : TextOverflow.ellipsis,
              style: BottlePage.nameEn,
            ),
          ],
        ],
      );
      if (!folds) return names;
      void turn() => setState(() => _open = !_open);
      return Semantics(
        key: const ValueKey<String>('bottle-name-unfold'),
        container: true,
        button: true,
        expanded: _open,
        onTap: turn,
        onTapHint: _open ? '이름 접기' : '이름 펼치기',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: turn,
          child: names,
        ),
      );
    },
  );
}

/// The small round mark after a name cut short, pointing up once open.
class _UnfoldMark extends StatelessWidget {
  const _UnfoldMark({required this.open});

  final bool open;

  @override
  Widget build(BuildContext context) => Container(
    width: BottlePage.unfold,
    height: BottlePage.unfold,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: AppColors.warmSand,
      shape: BoxShape.circle,
    ),
    child: AppIcon(
      open ? AppIconAsset.chevronUp : AppIconAsset.expand,
      size: AppSizes.iconXs,
      color: AppColors.actionPrimary,
    ),
  );
}
