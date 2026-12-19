import 'package:flutter/widgets.dart';

/// How the app turns an image address into an image. It starts as a plain
/// download, kept in memory for the session; `main` swaps in [fromServer]
/// over a loader that, on a phone, also keeps the file on the device, so a
/// photo downloads once and later launches read it from disk. A browser
/// keeps files by itself.
ImageProvider Function(String url) networkImageProvider = _download;

ImageProvider _download(String url) => NetworkImage(url);

/// [load] for addresses that may be relative to [server]: the contract sends
/// product photos as `/storage/v1/...`, and a screen showing one as it came
/// would ask the phone, not the server. A full address is loaded as it is.
ImageProvider Function(String url) fromServer(
  Uri server, [
  ImageProvider Function(String url) load = _download,
]) =>
    (url) => load(server.resolve(url).toString());
