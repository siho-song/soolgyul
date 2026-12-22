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
    this.bottleVector,
  });

  final List<ReadLine> lines;

  /// Whether [lines] are of one bottle cut out of the photo.
  final bool cut;

  /// The bottle as the server's check is shown it, while it is being made;
  /// it completes with `null` when the phone could not make it, and is
  /// `null` on a phone that cannot make one.
  final Future<Uint8List?>? bottlePhoto;

  /// The same bottle as the phone's picture model read it, while it is
  /// being read; it completes with `null` when the phone could not, and is
  /// `null` on a phone without the model.
  final Future<PhotoVector?>? bottleVector;

  /// [lines] as the server is sent them.
  List<LabelLine> get wire => <LabelLine>[
    for (final line in lines) line.toWire(),
  ];
}

/// Reads a label photo on the phone: the text of the one bottle it was
/// taken of, that bottle's photo, and the photo as the phone's picture
/// model reads it, which is what the server needs to name the drink. The
/// phone reads and picks the bottle; nothing more.
class LabelPhotoReader {
  const LabelPhotoReader();

  /// Reads the photo at [path]. Of a photo of several bottles only one is
  /// read, cut out: the one nearest the middle that shows any text. A photo
  /// of fewer than two, or none readable, is read whole. A caller that has
  /// found the photo's bottles already hands them in as [bottles].
  Future<LabelPhotoRead> read(
    LabelTextRecognizer recognizer,
    String path, {
    required bool Function() current,
    List<BottleBox>? bottles,
  }) async {
    final LabelBottleReader? reader = switch (recognizer) {
      final LabelBottleReader reader => reader,
      _ => null,
    };
    final BottleVectorReader? pictures = switch (recognizer) {
      final BottleVectorReader reader => reader,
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
        return LabelPhotoRead(
          lines: lines,
          cut: true,
          bottlePhoto: _bottlePhoto(reader, path, box),
          bottleVector: pictures?.bottleVector(path, box),
        );
      }
    }
    return LabelPhotoRead(
      lines: await recognizer.recognizeLines(path),
      bottlePhoto: reader == null ? null : _bottlePhoto(reader, path),
      bottleVector: reader == null ? null : pictures?.bottleVector(path),
    );
  }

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

/// Reads a label photo on the phone and asks the server which drinks it
/// may show: the server searches the catalog, ranks the drinks, decides how
/// sure it is, and has a model check its answer against the bottle's photo.
class LabelPhotoFinder {
  const LabelPhotoFinder(this._gateway);

  final CatalogSearchGateway _gateway;

  /// Reads the photo at [path] ([LabelPhotoReader.read]) and finds its
  /// drink. What was read is handed to [onRead] before it is searched, as
  /// long as [current] says the search still stands.
  Future<LabelDrinks> readAndFind(
    LabelTextRecognizer recognizer,
    String path, {
    required bool Function() current,
    required ValueChanged<LabelPhotoRead> onRead,
    ScanPhoto? scanPhoto,
  }) async {
    final read = await const LabelPhotoReader().read(
      recognizer,
      path,
      current: current,
    );
    if (!current()) return LabelDrinks.nothing;
    onRead(read);
    return find(read, scanPhoto: scanPhoto);
  }

  /// Asks the server for the drink of a label already read, with the
  /// bottle's photo. An unreadable scan can still be shared for review.
  Future<LabelDrinks> find(LabelPhotoRead read, {ScanPhoto? scanPhoto}) async {
    if (read.lines.isEmpty) {
      shareUnreadableScan(_gateway, scanPhoto);
      return LabelDrinks.nothing;
    }
    return _gateway.findLabelDrinks(
      read.wire,
      cut: read.cut,
      photo: await read.bottlePhoto,
      photoVector: await read.bottleVector,
      scanPhoto: scanPhoto,
    );
  }
}

/// An opted-in scan with no readable text needs no model or list update.
void shareUnreadableScan(CatalogSearchGateway gateway, ScanPhoto? photo) {
  if (photo == null) return;
  gateway.findLabelDrinks(const [], cut: false, scanPhoto: photo).ignore();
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
