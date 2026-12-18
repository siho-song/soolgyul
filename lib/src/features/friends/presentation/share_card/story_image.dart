import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../../design/app_theme.dart';
import '../../../../widgets/app_network_image.dart';
import '../../data/share_gateway.dart';
import 'share_card_view.dart';

/// The size of the story picture, in pixels.
const storyImageSize = Size(1080, 1920);

/// Draws the story picture of [card] (1080×1920, the card in the middle on
/// its own colour, as a story is shared) and gives its PNG bytes. The
/// photo is read before drawing; one that cannot be read leaves the card
/// without it. Drawn off screen, so it needs no widget of its own.
Future<Uint8List> buildStoryImage(
  ShareCard card, {
  ImageProvider? photo,
}) async {
  final given = photo ?? _photoOf(card);
  final ready = given == null ? null : await _loaded(given);
  const pixelRatio = 3.0;
  final logical = Size(
    storyImageSize.width / pixelRatio,
    storyImageSize.height / pixelRatio,
  );
  final tone = ShareCardView.toneOf(card.tone);
  final boundary = RenderRepaintBoundary();
  final view = ui.PlatformDispatcher.instance.views.first;
  final renderView = RenderView(
    view: view,
    configuration: ViewConfiguration(
      logicalConstraints: BoxConstraints.tight(logical),
      devicePixelRatio: 1,
    ),
    child: RenderPositionedBox(child: boundary),
  );
  final pipeline = PipelineOwner()..rootNode = renderView;
  renderView.prepareInitialFrame();
  final buildOwner = BuildOwner(focusManager: FocusManager());
  final root = RenderObjectToWidgetAdapter<RenderBox>(
    container: boundary,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(size: logical),
        child: Theme(
          data: AppTheme.light,
          child: DefaultTextStyle(
            style: AppTheme.light.textTheme.bodyMedium ?? const TextStyle(),
            child: SizedBox.fromSize(
              size: logical,
              child: ColoredBox(
                // The card's own tone, as Spotify's lyric card stands on its
                // own colour and only its shadow sets it apart.
                color: tone,
                child: Center(
                  child: SizedBox(
                    width: logical.width * .82,
                    child: ShareCardView(card, photo: ready),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  ).attachToRenderTree(buildOwner);
  buildOwner
    ..buildScope(root)
    ..finalizeTree();
  pipeline
    ..flushLayout()
    ..flushCompositingBits()
    ..flushPaint();
  final image = await boundary.toImage(pixelRatio: pixelRatio);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  if (bytes == null) throw StateError('the story picture was not drawn');
  return bytes.buffer.asUint8List();
}

ImageProvider? _photoOf(ShareCard card) {
  final url = card.photoUrl;
  return url == null || url.isEmpty ? null : networkImageProvider(url);
}

/// [provider] once its first frame is read into the image cache, so the
/// card draws it at once; null when it cannot be read.
Future<ImageProvider?> _loaded(ImageProvider provider) {
  final done = Completer<ImageProvider?>();
  final stream = provider.resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (_, _) {
      if (!done.isCompleted) done.complete(provider);
      stream.removeListener(listener);
    },
    onError: (_, _) {
      if (!done.isCompleted) done.complete(null);
      stream.removeListener(listener);
    },
  );
  stream.addListener(listener);
  return done.future.timeout(const Duration(seconds: 8), onTimeout: () => null);
}
