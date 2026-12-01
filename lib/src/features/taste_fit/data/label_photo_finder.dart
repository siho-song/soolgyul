import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../catalog/data/catalog_search_gateway.dart';
import 'label_layout.dart';
import 'label_text_recognizer.dart';

/// What a label photo read: the photo whole, or the one bottle it was
/// taken of, cut out, when the detector found several.
class LabelPhotoRead {
  const LabelPhotoRead({
    this.lines = const <ReadLine>[],
    this.cut = false,
    this.bottlePhoto,
  });

  final List<ReadLine> lines;

  /// Whether [lines] are of one bottle cut out of the photo.
  final bool cut;

  /// The bottle as the server's check is shown it, while it is being made;
  /// it completes with `null` when the phone could not make it, and is
  /// `null` on a phone that cannot make one.
  final Future<Uint8List?>? bottlePhoto;
}

/// Reads a label photo on the phone and asks the server which drink it
/// shows: the server searches the catalog, ranks the drinks and decides how
/// sure it is, and with the bottle's photo has a model check its answer.
/// The phone reads the text and picks the bottle; nothing more.
class LabelPhotoFinder {
  const LabelPhotoFinder(this._gateway, {this.checksAsFound = true});

  final CatalogSearchGateway _gateway;

  /// Whether the bottle's photo goes with the first question. A caller that
  /// reads photos before it is asked for their drinks says no, and has them
  /// checked ([checked]) when it is: the bottle's photo leaves the phone
  /// only then.
  final bool checksAsFound;

  /// Reads the photo at [path] and finds its drink. Of a photo of several
  /// bottles only one is read, cut out: the one nearest the middle that
  /// shows any text. A photo of fewer than two, or none readable, is read
  /// whole. What was read is handed to [onRead] before it is searched, as
  /// long as [current] says the search still stands, so a failed search
  /// can be repeated with [find].
  ///
  /// A caller that has found the photo's bottles already hands them in as
  /// [bottles]. [onPhotoRead] is called once the phone has read the photo,
  /// while the server is still out, so a caller with more photos can have
  /// the next one read.
  Future<LabelDrinks> readAndFind(
    LabelTextRecognizer recognizer,
    String path, {
    required bool Function() current,
    required void Function(LabelPhotoRead read) onRead,
    List<BottleBox>? bottles,
    void Function()? onPhotoRead,
  }) async {
    final LabelBottleReader? reader = switch (recognizer) {
      final LabelBottleReader reader => reader,
      _ => null,
    };
    if (reader != null) {
      var boxes = bottles ?? const <BottleBox>[];
      if (bottles == null) {
        try {
          boxes = await reader.findBottles(path);
        } on LabelTextRecognitionException {
          // The photo is read whole, as on a phone without the detector.
        }
      }
      for (final box in nearestMiddle(boxes)) {
        if (!current()) break;
        final List<ReadLine> lines;
        try {
          lines = await reader.readBottle(path, box);
        } on LabelTextRecognitionException {
          continue;
        }
        if (lines.isEmpty) continue;
        final read = LabelPhotoRead(
          lines: lines,
          cut: true,
          bottlePhoto: _bottlePhoto(reader, path, box),
        );
        if (current()) onRead(read);
        onPhotoRead?.call();
        return find(read);
      }
    }
    final read = LabelPhotoRead(
      lines: await recognizer.recognizeLines(path),
      bottlePhoto: reader == null ? null : _bottlePhoto(reader, path),
    );
    onPhotoRead?.call();
    if (current()) onRead(read);
    return find(read);
  }

  /// Asks the server for the drink of a label already read, with the
  /// bottle's photo when [checksAsFound]. A photo that read nothing asks
  /// nothing.
  Future<LabelDrinks> find(LabelPhotoRead read) async {
    if (read.lines.isEmpty) return LabelDrinks.nothing;
    return _gateway.findLabelDrinks(
      _wire(read),
      cut: read.cut,
      photo: checksAsFound ? await read.bottlePhoto : null,
    );
  }

  /// [found] as the server's check of the bottle's photo leaves it, once
  /// [found] names a drink and [read] has the photo. A check that gives no
  /// answer leaves [found] as it is.
  Future<LabelDrinks> checked(LabelDrinks found, LabelPhotoRead read) async {
    if (found.drinks.isEmpty) return found;
    final photo = await read.bottlePhoto;
    if (photo == null) return found;
    try {
      return await _gateway.findLabelDrinks(
        _wire(read),
        cut: read.cut,
        photo: photo,
      );
    } on CatalogSearchException {
      return found;
    }
  }

  static List<LabelLine> _wire(LabelPhotoRead read) => <LabelLine>[
    for (final line in read.lines) line.toWire(),
  ];

  /// The one bottle of the photo at [path] for the server's check.
  Future<Uint8List?> _bottlePhoto(
    LabelBottleReader reader,
    String path, [
    BottleBox? bottle,
  ]) async {
    try {
      return await reader.bottlePhoto(path, bottle);
    } on LabelTextRecognitionException {
      return null;
    }
  }
}

/// [bottles], the one whose middle is nearest the photo's first.
@visibleForTesting
List<BottleBox> nearestMiddle(List<BottleBox> bottles) {
  double away(BottleBox bottle) {
    final x = (bottle.left + bottle.right) / 2 - 0.5;
    final y = (bottle.top + bottle.bottom) / 2 - 0.5;
    return x * x + y * y;
  }

  return [...bottles]..sort((a, b) => away(a).compareTo(away(b)));
}
