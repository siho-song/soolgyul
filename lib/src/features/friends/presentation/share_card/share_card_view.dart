import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show TextInputFormatter, TextEditingValue, TextSelection;

import '../../../../design/app_tokens.dart';
import '../../../../widgets/app_brand_logo.dart';
import '../../../../widgets/app_snack_bar.dart';
import '../../../../widgets/app_network_image.dart';
import '../../../../widgets/drink_photo_placeholder.dart';
import '../../../../widgets/word_wrapped_text.dart';
import '../../data/friends_words.dart';
import '../../data/share_gateway.dart';

/// The share card of one record, drawn as the server wrote it: the bottle's
/// photo and name over the kind line and the place, the sender's words, the
/// detail lines and the wordmark,
/// on the colour the server chose. Every size follows the width it is given
/// ([designWidth] is the width the sizes below are written for), so the
/// sheet's preview and the story picture are the same drawing.
class ShareCardView extends StatelessWidget {
  const ShareCardView(
    this.card, {
    this.photo,
    this.quote,
    this.hint,
    this.editor,
    super.key,
  });

  final ShareCard card;

  /// The words in the middle while the sender writes them; null reads
  /// `card.quote`.
  final String? quote;

  /// Shown faint in the middle when there are no words yet.
  final String? hint;

  /// When set, the card is being written on: the middle is a field on this
  /// controller, drawn as the quote is (the same colour, face and sizes), with
  /// [hint] faint in it while empty and the cursor already in it. [quote] is
  /// not read then. Null draws the card to be read only.
  final TextEditingController? editor;

  /// The bottle's picture; null reads `card.photoUrl`. A card without
  /// either has no picture.
  final ImageProvider? photo;

  static const designWidth = 320.0;

  // Sizes at [designWidth], taken from Spotify's lyric card: a small name
  // over a dim line, the words in a modest bold, a 3:4 card on a deep
  // shadow.
  static const _nameSize = 13.0;
  static const _lineSize = 11.0;
  static const _footerSize = 10.5;
  static const _cornerRadius = 26.0;
  static const _photoRadius = 12.0;
  static const _labelWidth = 38.0;
  static const _dotSize = 4.5;
  static const _dotGap = 2.0;
  static const _levelGap = 8.0;

  /// The message's sizes, the biggest for a short one down to [quoteMinSize].
  static const quoteSizes = <double>[17.5, 15.5, 14, 13];
  static const quoteMinSize = 13.0;

  /// The card's height over its width: 3:4, a little taller than wide.
  static const heightRatio = 4 / 3;

  /// The server's `#RRGGBB` tone; the app's own colour when it is unreadable.
  static Color toneOf(String tone) {
    final hex = tone.startsWith('#') ? tone.substring(1) : tone;
    final value = hex.length == 6 ? int.tryParse(hex, radix: 16) : null;
    return value == null
        ? AppColors.actionPrimary
        : Color(value).withAlpha(255);
  }

  /// The most the quote's size can be for its length: a short one big, a
  /// long one smaller, never under [quoteMinSize].
  static double quoteSize(String quote) {
    final length = quote.runes.length;
    if (length <= 40) return quoteSizes[0];
    if (length <= 80) return quoteSizes[1];
    if (length <= 120) return quoteSizes[2];
    return quoteMinSize;
  }

  ImageProvider? get _photo {
    final given = photo;
    if (given != null) return given;
    final url = card.photoUrl;
    return url == null || url.isEmpty ? null : networkImageProvider(url);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.hasBoundedWidth
          ? constraints.maxWidth
          : designWidth;
      final s = width / designWidth;
      final image = _photo;
      final white = Colors.white;
      final words = (quote ?? card.quote ?? '').trim();
      final place = card.place;
      TextStyle small(double alpha) => TextStyle(
        color: white.withValues(alpha: alpha),
        fontSize: _lineSize * s,
        height: 1.35,
        fontWeight: FontWeight.w400,
      );
      return Container(
        key: const ValueKey<String>('share-card'),
        width: width,
        height: width * heightRatio,
        padding: EdgeInsets.all(26 * s),
        decoration: BoxDecoration(
          color: toneOf(card.tone),
          borderRadius: BorderRadius.circular(_cornerRadius * s),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: .45),
              blurRadius: 30 * s,
              offset: Offset(0, 8 * s),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                if (image != null) ...<Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(_photoRadius * s),
                    child: Container(
                      key: const ValueKey<String>('share-card-photo'),
                      width: 62 * s,
                      height: 62 * s,
                      color: Colors.white,
                      padding: EdgeInsets.all(3 * s),
                      child: Image(
                        image: image,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) =>
                            const DrinkPhotoPlaceholder(),
                      ),
                    ),
                  ),
                  SizedBox(width: 19 * s),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      WordWrappedText(
                        card.name,
                        maxLines: 2,
                        style: TextStyle(
                          color: white,
                          fontSize: _nameSize * s,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: 2 * s),
                      if (card.line.isNotEmpty)
                        Text(
                          card.line,
                          key: const ValueKey<String>('share-card-line'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: small(.6),
                        ),
                      if (place != null && place.isNotEmpty)
                        Text(
                          place,
                          key: const ValueKey<String>('share-card-place'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: small(.6),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 24 * s),
            Expanded(
              child: editor != null
                  ? _QuoteEditor(editor!, hint: hint ?? '', scale: s)
                  : words.isEmpty
                  ? (hint == null
                        ? const SizedBox.shrink()
                        : _Quote(hint!, scale: s, faint: true))
                  : _Quote(words, scale: s),
            ),
            SizedBox(height: 12 * s),
            for (final (index, row) in card.details.indexed)
              _DetailRow(row, index: index, scale: s),
            SizedBox(height: 14 * s),
            _Wordmark(height: 13 * s),
          ],
        ),
      );
    },
  );
}

/// One labelled row of the card, as the tasting note writes it: a dim
/// label in a column of its own and the value to its right, one line; the
/// levels of a taste row stand side by side, each a label and five dots,
/// and go on to a second line when they cannot fit one.
class _DetailRow extends StatelessWidget {
  const _DetailRow(this.row, {required this.index, required this.scale});

  final ShareCardRow row;
  final int index;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final s = scale;
    final style = TextStyle(
      color: Colors.white.withValues(alpha: .75),
      fontSize: ShareCardView._footerSize * s,
      height: 1.45,
      fontWeight: FontWeight.w500,
    );
    final levels = row.levels;
    return Row(
      key: ValueKey<String>('share-card-detail-$index'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: ShareCardView._labelWidth * s,
          child: Text(
            row.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style.copyWith(color: Colors.white.withValues(alpha: .5)),
          ),
        ),
        Expanded(
          child: levels != null && levels.isNotEmpty
              ? Wrap(
                  spacing: ShareCardView._levelGap * s,
                  children: <Widget>[
                    for (final (n, level) in levels.indexed)
                      _Level(level, style: style, scale: s, row: index, n: n),
                  ],
                )
              : Text(
                  row.text ?? '',
                  key: ValueKey<String>('share-card-detail-text-$index'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
        ),
      ],
    );
  }
}

/// A taste level: its label and five dots, as many filled as the level.
class _Level extends StatelessWidget {
  const _Level(
    this.level, {
    required this.style,
    required this.scale,
    required this.row,
    required this.n,
  });

  final ShareCardLevel level;
  final TextStyle style;
  final double scale;
  final int row;
  final int n;

  @override
  Widget build(BuildContext context) {
    final filled = level.level.clamp(0, ShareCardLevel.levelMax);
    return Row(
      key: ValueKey<String>('share-card-level-$row-$n'),
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(level.label, maxLines: 1, style: style),
        SizedBox(width: 3 * scale),
        for (var dot = 0; dot < ShareCardLevel.levelMax; dot++)
          Container(
            key: ValueKey<String>(
              'share-card-dot-$row-$n-$dot-${dot < filled ? 'on' : 'off'}',
            ),
            width: ShareCardView._dotSize * scale,
            height: ShareCardView._dotSize * scale,
            margin: EdgeInsets.only(
              right: dot == ShareCardLevel.levelMax - 1
                  ? 0
                  : ShareCardView._dotGap * scale,
            ),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: dot < filled ? .85 : .25),
            ),
          ),
      ],
    );
  }
}

/// The quote, left aligned under the head, in the biggest size its length
/// allows that holds it; past the room at the smallest size it is cut with
/// "…".
class _Quote extends StatelessWidget {
  const _Quote(this.quote, {required this.scale, this.faint = false});

  final String quote;
  final double scale;

  /// The hint before any words: drawn faint.
  final bool faint;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final color = Colors.white.withValues(alpha: faint ? .45 : 1);
      final size = _quoteFontSize(context, constraints, quote, scale);
      final styleAt = _quoteStyle(color);
      final room = _quoteRoom(constraints, size, scale);
      return Align(
        alignment: Alignment.topLeft,
        child: WordWrappedText(
          quote,
          key: ValueKey<String>(faint ? 'share-card-hint' : 'share-card-quote'),
          maxLines: room < 1 ? 1 : room,
          style: styleAt(size * scale),
        ),
      );
    },
  );
}

/// The wordmark drawn in white, at the card's foot.
class _Wordmark extends StatelessWidget {
  const _Wordmark({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Opacity(
      opacity: .85,
      child: ColorFiltered(
        colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
        child: Image.asset(
          AppBrandLogo.assetPath,
          height: height,
          semanticLabel: '술결',
          filterQuality: FilterQuality.medium,
        ),
      ),
    ),
  );
}

const _quoteHeight = 1.5;

TextStyle Function(double) _quoteStyle(Color color) =>
    (size) => TextStyle(
      color: color,
      fontSize: size,
      height: _quoteHeight,
      fontWeight: FontWeight.w700,
    );

int _quoteRoom(BoxConstraints constraints, double size, double scale) =>
    (constraints.maxHeight / (size * scale * _quoteHeight)).floor();

/// The biggest size (at the design width) that holds [quote] in the room.
double _quoteFontSize(
  BuildContext context,
  BoxConstraints constraints,
  String quote,
  double scale,
) {
  final style = _quoteStyle(Colors.white);
  final cap = ShareCardView.quoteSize(quote);
  for (final candidate in ShareCardView.quoteSizes) {
    if (candidate > cap) continue;
    final lines = wordWrapLines(
      quote,
      DefaultTextStyle.of(context).style.merge(style(candidate * scale)),
      constraints.maxWidth,
      direction: Directionality.of(context),
      scaler: MediaQuery.textScalerOf(context),
    ).length;
    if (lines <= _quoteRoom(constraints, candidate, scale)) return candidate;
  }
  return ShareCardView.quoteMinSize;
}

/// The card's middle while it is written on: a field drawn as the quote is,
/// shrinking with its length to the minimum, focused on opening.
class _QuoteEditor extends StatelessWidget {
  const _QuoteEditor(
    this.controller, {
    required this.hint,
    required this.scale,
  });

  final TextEditingController controller;
  final String hint;
  final double scale;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final text = controller.text;
        final size = _quoteFontSize(
          context,
          constraints,
          text.isEmpty ? hint : text,
          scale,
        );
        final style = _quoteStyle(Colors.white)(size * scale);
        return TextField(
          key: const ValueKey<String>('share-message'),
          controller: controller,
          autofocus: true,
          maxLines: null,
          expands: true,
          textAlignVertical: TextAlignVertical.top,
          inputFormatters: <TextInputFormatter>[
            _MessageLimit(
              ShareWords.messageMax,
              onLimit: () => showAppSnackBar(context, ShareWords.tooLong),
            ),
          ],
          cursorColor: Colors.white,
          style: style,
          decoration: InputDecoration(
            // The app's field look (a white box with an outline) is not
            // the card's: the words sit straight on the card's colour.
            isCollapsed: true,
            filled: false,
            contentPadding: EdgeInsets.zero,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            errorBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
            focusedErrorBorder: InputBorder.none,
            hintText: hint,
            hintStyle: style.copyWith(
              color: Colors.white.withValues(alpha: .45),
            ),
          ),
        );
      },
    ),
  );
}

/// Stops the message at [max] letters; going past it, by typing or pasting,
/// keeps what fits and calls [onLimit] once for that edit.
class _MessageLimit extends TextInputFormatter {
  _MessageLimit(this.max, {required this.onLimit});

  final int max;
  final VoidCallback onLimit;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.runes.length <= max) return newValue;
    onLimit();
    final kept = String.fromCharCodes(newValue.text.runes.take(max));
    return TextEditingValue(
      text: kept,
      selection: TextSelection.collapsed(offset: kept.length),
    );
  }
}
