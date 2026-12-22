import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/analytics.dart';
import '../../../core/errors/error_report.dart';
import '../../../core/ids.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_top_bar.dart';
import '../../../widgets/edge_swipe_back.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../catalog/data/catalog_search_gateway.dart';
import '../../catalog/data/discovery_events.dart';
import '../data/fit_judgments.dart';
import '../data/label_layout.dart';
import '../data/label_photo_finder.dart';
import '../data/label_photo_picker.dart';
import '../data/label_text_recognizer.dart';
import '../data/taste_fit_gateway.dart';
import 'label_camera_screen.dart';
import 'label_results_screen.dart';
import 'label_scan_flow.dart'
    show
        LabelScanFlow,
        countPhotoFindLeft,
        labelCameraLeaveBody,
        labelCameraLeaveTitle,
        labelCameraStayLabel,
        labelLeaveLabel,
        labelResultsLeaveBody,
        labelResultsStayLabel,
        labelSearchAddedNotice,
        labelSearchListedNotice,
        labelSearchTitle;
import 'taste_fit_search_screen.dart';
import 'widgets/label_reading_screen.dart';
import 'widgets/label_shots_review_screen.dart';
import 'widgets/scan_photo_consent.dart';

const String photoDrinksMoreLabel = '다른 사진';
const String photoDrinksRetakeLabel = '다른 사진 고르기';
const String photoDrinksNoneNote = '술 이름이 잘 보이는 사진을 고르거나\n이름으로 검색해 보세요.';
const String menuDrinksGuide = labelCameraMenuGuide;
const String menuDrinksNoneNote = '술 이름이 잘 보이게 다시 찍거나\n이름으로 검색해 보세요.';
const String photoDrinksLeaveTitle = '결과를 닫을까요?';
const String photoDrinksLeaveBody = labelResultsLeaveBody;

/// Hands over the photos of a list, none when the member closed without
/// any; [more] when they are asked for from the list, which then stands
/// behind the camera. [kept] are photos taken before, back from their
/// reading: the camera opens with them in its stack.
typedef PhotoListPicker =
    Future<List<XFile>> Function({bool more, List<XFile> kept});

/// [pick], which stands in for the camera with one photo at a time (tests
/// and probes), as photos of a list.
PhotoListPicker? onePhotoEach(LabelPhotoPicker? pick) => switch (pick) {
  final pick? =>
    ({bool more = false, List<XFile> kept = const <XFile>[]}) async => <XFile>[
      ?await pick(),
    ],
  null => null,
};

/// Takes photos of [list] (a menu with the camera, several at a time; a
/// cart from the album) and, when some are taken, opens the drinks they
/// name ([PhotoDrinksFlow]); completes when the reader has closed them.
/// [pickPhotos] stands in for the camera or the album. With
/// [bottleRecognizer] a photo from the album is also read as a photo of a
/// bottle.
Future<void> openPhotoDrinksFlow(
  BuildContext context, {
  required PhotoList list,
  required CatalogSearchGateway catalogSearchGateway,
  required ListPhotoReader reader,
  LabelTextRecognizer? bottleRecognizer,
  required FitJudgmentLog judgments,
  required ValueChanged<TasteFitSelection> onSelect,
  PhotoListPicker? pickPhotos,
  TasteFitGateway? tasteFitGateway,
  DiscoveryEventGateway? discoveryEvents,
  VoidCallback? onStartRecord,
  Analytics analytics = const NoAnalytics(),
}) async {
  final navigator = Navigator.of(context);
  final PhotoListPicker pick =
      pickPhotos ??
      switch (list) {
        PhotoList.menu =>
          ({bool more = false, List<XFile> kept = const <XFile>[]}) =>
              shootMenu(navigator, more: more, kept: kept),
        PhotoList.cart || PhotoList.unknown =>
          ({bool more = false, List<XFile> kept = const <XFile>[]}) =>
              pickPhotoFromAlbum(),
      };
  final photos = await pick();
  if (photos.isEmpty) {
    countPhotoFindLeft(analytics, kind: list.name, stage: 'camera');
    return;
  }
  if (!context.mounted) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PhotoDrinksFlow(
        list: list,
        photos: photos,
        catalogSearchGateway: catalogSearchGateway,
        reader: reader,
        // A menu is shot as a menu; what comes from the album may be either.
        bottleRecognizer: list == PhotoList.menu ? null : bottleRecognizer,
        pickPhotos: pick,
        onSelect: onSelect,
        tasteFitGateway: tasteFitGateway,
        discoveryEvents: discoveryEvents,
        onStartRecord: onStartRecord,
        judgments: judgments,
        analytics: analytics,
      ),
    ),
  );
}

/// The home's camera: one bottle's label at a time, or a menu, as the
/// member picks over the shutter ([LabelScanFlow]). A menu's photos go on
/// to the drinks they name ([PhotoDrinksFlow]) in the camera's place.
Future<void> openScanCamera(
  BuildContext context, {
  required CatalogSearchGateway catalogSearchGateway,
  required LabelTextRecognizer recognizer,
  required ListPhotoReader reader,
  required FitJudgmentLog judgments,
  required ValueChanged<TasteFitSelection> onSelect,
  TasteFitGateway? tasteFitGateway,
  DiscoveryEventGateway? discoveryEvents,
  VoidCallback? onStartRecord,
  Analytics analytics = const NoAnalytics(),
}) => Navigator.of(context).push<void>(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (camera) => LabelScanFlow(
      catalogSearchGateway: catalogSearchGateway,
      recognizer: recognizer,
      onSelect: onSelect,
      tasteFitGateway: tasteFitGateway,
      discoveryEvents: discoveryEvents,
      onStartRecord: onStartRecord,
      judgments: judgments,
      analytics: analytics,
      onMenuPhotos: (photos) {
        // Taken before the camera's page goes.
        final navigator = Navigator.of(camera);
        navigator.pushReplacement(
          MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (_) => PhotoDrinksFlow(
              list: PhotoList.menu,
              photos: photos,
              catalogSearchGateway: catalogSearchGateway,
              reader: reader,
              pickPhotos:
                  ({bool more = false, List<XFile> kept = const <XFile>[]}) =>
                      shootMenu(navigator, more: more, kept: kept),
              onSelect: onSelect,
              tasteFitGateway: tasteFitGateway,
              discoveryEvents: discoveryEvents,
              onStartRecord: onStartRecord,
              judgments: judgments,
              analytics: analytics,
            ),
          ),
        );
      },
    ),
  ),
);

/// The album, for screenshots or photos already on the phone: as many at
/// once as the menu camera takes ([labelCameraShotsMax]). A picker that
/// lets more through keeps the first of them.
Future<List<XFile>> pickPhotoFromAlbum({
  Future<List<XFile>> Function()? openAlbum,
}) async {
  final List<XFile> photos;
  try {
    photos =
        await (openAlbum ??
            () => ImagePicker().pickMultiImage(limit: labelCameraShotsMax))();
  } on PlatformException catch (error) {
    // A second tap opens the album again and cancels the first request;
    // the first one ends with nothing picked.
    if (error.code == 'multiple_request') return const [];
    rethrow;
  }
  return photos.take(labelCameraShotsMax).toList();
}

/// The label camera for the pages of a menu ([MenuCamera]).
Future<List<XFile>> shootMenu(
  NavigatorState navigator, {
  bool more = false,
  List<XFile> kept = const <XFile>[],
}) async =>
    await navigator.push<List<XFile>>(
      MaterialPageRoute<List<XFile>>(
        fullscreenDialog: true,
        builder: (_) => MenuCamera(more: more, kept: kept),
      ),
    ) ??
    const <XFile>[];

/// The label camera for the pages of a menu: each photo lies in the stack
/// at the left of the shutter, up to [labelCameraShotsMax], and 결과 보기
/// hands them all over. Closing with photos taken asks first.
class MenuCamera extends StatefulWidget {
  const MenuCamera({this.more = false, this.kept = const <XFile>[], super.key});

  /// Opened from the list (더 찍기): the top left is the way back to it.
  final bool more;

  /// The photos in the stack as it opens: taken before, back from their
  /// reading.
  final List<XFile> kept;

  @override
  State<MenuCamera> createState() => _MenuCameraState();
}

class _MenuCameraState extends State<MenuCamera> {
  late List<XFile> _shots = widget.kept;
  bool _reviewing = false;

  void _shot(LabelShot shot) {
    if (_shots.length >= labelCameraShotsMax) return;
    setState(() => _shots = <XFile>[..._shots, shot.file]);
  }

  void _delete(XFile shot) => setState(() {
    _shots = <XFile>[
      for (final other in _shots)
        if (other.path != shot.path) other,
    ];
    if (_shots.isEmpty) _reviewing = false;
  });

  Future<void> _leave() async {
    if (_shots.isNotEmpty) {
      final leave = await showAppDialog<bool>(
        context: context,
        builder: (context) => AppDialogBody(
          title: labelCameraLeaveTitle,
          body: labelCameraLeaveBody,
          actions: <Widget>[
            AppButton(
              label: labelCameraStayLabel,
              onPressed: () => Navigator.of(context).pop(false),
              variant: AppButtonVariant.neutral,
              size: AppButtonSize.popup,
            ),
            AppButton(
              key: const ValueKey<String>('menu-camera-leave'),
              label: labelLeaveLabel,
              onPressed: () => Navigator.of(context).pop(true),
              size: AppButtonSize.popup,
            ),
          ],
        ),
      );
      if (!(leave ?? false)) return;
    }
    if (mounted) Navigator.of(context).pop(const <XFile>[]);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_reviewing) {
          setState(() => _reviewing = false);
        } else {
          unawaited(_leave());
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          LabelCameraScreen(
            guide: menuDrinksGuide,
            shots: _shots,
            onShot: _shot,
            onClose: () => unawaited(_leave()),
            onBackToResults: widget.more ? () => unawaited(_leave()) : null,
            onReviewShots: () => setState(() => _reviewing = true),
            onResults: () => Navigator.of(context).pop(_shots),
          ),
          if (_reviewing)
            LabelShotsReviewScreen(
              shots: _shots,
              onDelete: _delete,
              onClose: () => setState(() => _reviewing = false),
            ),
        ],
      ),
    );
  }
}

/// The drinks photos of a list of them name (a menu, a shopping app's
/// cart or deal list), from reading them to the list: the phone reads each
/// photo's lines and sends them; the server names the catalog drinks in
/// them, adds them to this judgment's list and answers the list, which the
/// label camera's list shows as it comes. A photo from the album may be of
/// a bottle instead: the phone also reads it as the camera reads a shot
/// ([bottleRecognizer]) and the server tells which it is. 더 찍기 (a menu)
/// or 다른 사진 (a cart) adds what more photos name; 검색 adds a drink by its
/// name. Closing the list asks first.
class PhotoDrinksFlow extends StatefulWidget {
  const PhotoDrinksFlow({
    required this.list,
    required this.photos,
    required this.catalogSearchGateway,
    required this.reader,
    required this.pickPhotos,
    required this.judgments,
    required this.onSelect,
    this.bottleRecognizer,
    this.tasteFitGateway,
    this.discoveryEvents,
    this.onStartRecord,
    this.analytics = const NoAnalytics(),
    super.key,
  });

  /// 기록하기 on the list of a member without a card: starts their first
  /// record once this page has closed. `null` shows no button.
  final VoidCallback? onStartRecord;

  final PhotoList list;

  /// The photos read first, oldest first.
  final List<XFile> photos;

  /// The name search of 검색.
  final CatalogSearchGateway catalogSearchGateway;
  final ListPhotoReader reader;

  /// Reads a photo as a photo of one bottle, as the label camera does, to
  /// send beside its lines; `null` where every photo is a list (a menu's
  /// camera).
  final LabelTextRecognizer? bottleRecognizer;
  final PhotoListPicker pickPhotos;

  /// Opens a listed drink's fit page.
  final ValueChanged<TasteFitSelection> onSelect;
  final TasteFitGateway? tasteFitGateway;

  final DiscoveryEventGateway? discoveryEvents;

  /// The judgment's list, held by the server, which 최근 스캔한 술 shows.
  final FitJudgmentLog judgments;

  /// Counts where the member leaves ([countPhotoFindLeft]).
  final Analytics analytics;

  @override
  State<PhotoDrinksFlow> createState() => _PhotoDrinksFlowState();
}

class _PhotoDrinksFlowState extends State<PhotoDrinksFlow> {
  /// The photos being read, oldest first.
  late List<XFile> _photos = widget.photos;
  late final _consent = ScanPhotoConsent(
    widget.list == PhotoList.menu
        ? FitJudgmentSource.menu
        : FitJudgmentSource.album,
    widget.reader,
  );

  /// How many of [_photos] the phone has read.
  int get _readCount =>
      _photos.where((photo) => _phoneRead.contains(photo.path)).length;
  bool _reading = true;
  bool _failed = false;

  /// What the reading failed with, which says whether the connection did.
  Object? _failure;

  /// Whether a list stands behind the reading (다른 사진).
  bool _listed = false;

  /// How many listed drinks the member opened.
  int _opened = 0;

  /// The judgment's list as the server last answered it.
  FitListView? _list;

  /// Goes up with every reading, so a reading left behind moves no page;
  /// its answers still join the list.
  int _run = 0;

  /// Each photo's answer by its path: read on the phone one photo at a
  /// time and sent as soon as it is read. Going back does not stop it, and
  /// the same photo asked for again takes this answer instead of being
  /// read and sent again. A failed answer is let go, so trying again sends
  /// the photo again.
  final Map<String, Future<Object?>> _answers = <String, Future<Object?>>{};

  /// The photos the phone has read, and the end of the last one's reading.
  final Set<String> _phoneRead = <String>{};
  Future<void> _phoneTurn = Future<void>.value();

  /// The id this judgment's list is kept under.
  final String _judgmentId = createUuidV4();

  @override
  void initState() {
    super.initState();
    if (widget.reader is ScanPhotoEncoder) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_read(_photos));
      });
    } else {
      unawaited(_read(_photos));
    }
  }

  bool _current(int run) => mounted && run == _run;

  /// Reads [photos] and sends each to the server as soon as it is read;
  /// the list shows the newest answer once all are answered. A photo the
  /// server gave no answer for is left out, as a bottle's is: the reading
  /// fails only when no photo was answered.
  Future<void> _read(List<XFile> photos) async {
    final run = ++_run;
    setState(() {
      _photos = photos;
      _reading = true;
      _failed = false;
      _failure = null;
    });
    try {
      await _consent.ask(context, photos);
      if (!_current(run)) return;
      // Each failure waits for the others to be answered before it is told.
      final lists = await Future.wait(<Future<Object?>>[
        for (final photo in photos) _answer(photo),
      ]);
      if (!mounted) return;
      if (!_current(run)) {
        // Gone back from, the reading still adds what it found.
        setState(() => lists.forEach(_take));
        return;
      }
      if (lists.isNotEmpty && lists.every((list) => list == _unanswered)) {
        setState(() => _failed = true);
        return;
      }
      setState(() {
        for (final list in lists) {
          _take(list);
        }
        _listed = true;
        _reading = false;
      });
    } catch (error, stack) {
      reportError(error, stack, where: 'photo drinks');
      if (_current(run)) {
        setState(() {
          _failed = true;
          _failure = error;
        });
      }
    }
  }

  Future<Object?> _answer(XFile photo) =>
      _answers[photo.path] ??= _readAndSend(photo);

  Future<Object?> _readAndSend(XFile photo) async {
    final path = photo.path;
    final before = _phoneTurn;
    final turn = Completer<void>();
    _phoneTurn = turn.future;
    try {
      final List<ReadLine> lines;
      final BottleOfPhoto? bottle;
      final ScanPhoto? scanPhoto;
      try {
        await before;
        lines = await _lines(photo);
        bottle = lines.isEmpty ? null : await _bottle(photo);
        scanPhoto = await _consent.encode(photo);
      } finally {
        turn.complete();
        _phoneRead.add(path);
        if (mounted) setState(() {});
      }
      final answer = await _send(lines, bottle, scanPhoto);
      if (answer == _unanswered) _letGo(path);
      return answer;
    } catch (_) {
      _letGo(path);
      rethrow;
    }
  }

  void _letGo(String path) {
    _answers.remove(path);
    _phoneRead.remove(path);
  }

  Future<List<ReadLine>> _lines(XFile photo) async {
    try {
      return await widget.reader.readList(photo.path);
    } on LabelTextRecognitionException {
      // A photo that cannot be read names no drink.
      return const <ReadLine>[];
    }
  }

  /// How [photo] reads as a photo of one bottle; `null` where every photo
  /// is a list, and for a photo that reads nothing that way.
  Future<BottleOfPhoto?> _bottle(XFile photo) async {
    final recognizer = widget.bottleRecognizer;
    if (recognizer == null) return null;
    try {
      final read = await const LabelPhotoReader().read(
        recognizer,
        photo.path,
        current: () => mounted,
      );
      if (read.lines.isEmpty) return null;
      return (
        lines: read.wire,
        cut: read.cut,
        photo: await read.bottlePhoto,
        photoVector: await read.bottleVector,
      );
    } on LabelTextRecognitionException {
      return null;
    }
  }

  /// Stands for the answer to a photo the server gave none for.
  static const Object _unanswered = Object();

  /// The list after the photo read as [lines]; `null` for a photo that
  /// read nothing, [_unanswered] for one the server gave no answer for,
  /// [_failure] then saying why.
  Future<Object?> _send(
    List<ReadLine> lines,
    BottleOfPhoto? bottle,
    ScanPhoto? scanPhoto,
  ) async {
    if (lines.isEmpty) {
      shareUnreadableScan(widget.catalogSearchGateway, scanPhoto);
      return null;
    }
    try {
      return await widget.judgments.addPhoto(
        _judgmentId,
        widget.list,
        <PhotoLine>[
          for (final line in lines)
            PhotoLine(text: line.text, left: line.left, top: line.top),
        ],
        bottle: bottle,
        scanPhoto: scanPhoto,
      );
    } on FitListException catch (error) {
      _failure = error;
      return _unanswered;
    }
  }

  /// Takes [list] when it is newer than the one held; called while the
  /// state is set.
  void _take(Object? list) {
    if (list is! FitListView) return;
    _list = _list?.newer(list) ?? list;
  }

  Future<void> _more() async {
    final photos = await widget.pickPhotos(more: true);
    if (photos.isEmpty || !mounted) return;
    await _read(photos);
  }

  void _select(FitListRowView row) {
    _opened += 1;
    widget.discoveryEvents?.record(
      DiscoveryEvent.fitView,
      DiscoverySurface.tasteFit,
      drinkId: row.drink.id,
    );
    widget.onSelect((
      drink: row.drink,
      verdict: row.verdict,
      noCardsNote: _list?.noCardsNote,
      judged: true,
    ));
  }

  /// The name search over the list: the drink chosen there joins the list.
  Future<void> _search() async {
    final chosen = await Navigator.of(context).push<TasteFitSelection>(
      MaterialPageRoute<TasteFitSelection>(
        builder: (context) => Scaffold(
          appBar: AppTopBar.back(
            onPressed: () => Navigator.of(context).pop(),
            title: labelSearchTitle,
          ),
          body: SafeArea(
            top: false,
            child: TasteFitSearchScreen(
              catalogSearchGateway: widget.catalogSearchGateway,
              tasteFitGateway: widget.tasteFitGateway,
              discoveryEvents: widget.discoveryEvents,
              onSelect: (selection) => Navigator.of(context).pop(selection),
              // Back to this list's own camera: a photo from there joins
              // the same list.
              onTakePhoto: () {
                Navigator.of(context).pop();
                unawaited(_more());
              },
            ),
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    await _add(chosen.drink);
  }

  /// Adds [drink], picked by name or told as the bottle of [name] (a name
  /// several go by), to the list, and says so. Told to be the bottle
  /// already listed for the name, only the name leaves and nothing is said.
  Future<void> _add(CatalogDrink drink, {FitListNameView? name}) async {
    final listed = _list?.holds(drink.id) ?? false;
    if (listed && name == null) {
      showAppSnackBar(context, labelSearchListedNotice);
      return;
    }
    final FitListView list;
    try {
      list = await widget.judgments.addDrink(
        _judgmentId,
        widget.list == PhotoList.menu
            ? FitJudgmentSource.menu
            : FitJudgmentSource.album,
        drink.id,
        name: name?.name,
      );
    } on FitListException {
      if (mounted) showAppSnackBar(context, tasteFitJudgeFailedMessage);
      return;
    }
    if (!mounted) return;
    setState(() => _take(list));
    if (!listed) {
      showAppSnackBar(context, labelSearchAddedNotice(drink.displayName));
    }
  }

  Future<void> _leave() async {
    final leave = await showAppDialog<bool>(
      context: context,
      builder: (context) => AppDialogBody(
        title: photoDrinksLeaveTitle,
        // Only a list kept on 최근 스캔한 술 can be seen there again.
        body: (_list?.all.isNotEmpty ?? false) ? photoDrinksLeaveBody : null,
        actions: <Widget>[
          AppButton(
            label: labelResultsStayLabel,
            onPressed: () => Navigator.of(context).pop(false),
            variant: AppButtonVariant.neutral,
            size: AppButtonSize.popup,
          ),
          AppButton(
            key: const ValueKey<String>('photo-drinks-leave'),
            label: labelLeaveLabel,
            onPressed: () => Navigator.of(context).pop(true),
            size: AppButtonSize.popup,
          ),
        ],
      ),
    );
    if ((leave ?? false) && mounted) _close();
  }

  void _close() {
    countPhotoFindLeft(
      widget.analytics,
      kind: widget.list.name,
      stage: 'results',
      found: _list?.rows.length ?? 0,
      opened: _opened,
    );
    Navigator.of(context).pop();
  }

  /// 기록하기: the list is kept on 최근 스캔한 술, so the page closes
  /// without asking and the record starts.
  VoidCallback? get _startRecord => switch (widget.onStartRecord) {
    final start? => () {
      _close();
      start();
    },
    null => null,
  };

  /// From the reading of a menu back to its camera, the photos kept in its
  /// stack, as from a bottle's; closed from there, back to the list, or
  /// out when there is none yet. From the reading of an album's photos,
  /// straight back to the list or out. The reading goes on behind: its
  /// answers join the list, and the same photos asked for again wait for
  /// it instead of starting over.
  Future<void> _backFromReading() async {
    _run += 1;
    setState(() => _failed = false);
    if (widget.list == PhotoList.menu) {
      final photos = await widget.pickPhotos(more: _listed, kept: _photos);
      if (!mounted) return;
      if (photos.isNotEmpty) {
        await _read(photos);
        return;
      }
    }
    if (!_listed) {
      countPhotoFindLeft(
        widget.analytics,
        kind: widget.list.name,
        stage: 'reading',
        photos: _photos.length,
      );
      Navigator.of(context).pop();
      return;
    }
    setState(() => _reading = false);
  }

  /// The system back, and the iPhone's swipe from the left edge.
  void _back() => unawaited(_reading ? _backFromReading() : _leave());

  @override
  Widget build(BuildContext context) {
    final menu = widget.list == PhotoList.menu;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: EdgeSwipeBack(
        enabled: !kIsWeb && Theme.of(context).platform == TargetPlatform.iOS,
        onBack: _back,
        child: _reading
            ? LabelReadingScreen(
                shots: _photos,
                read: _photos.length > 1 ? _readCount : null,
                failed: _failed,
                failure: _failure,
                onBack: () => unawaited(_backFromReading()),
                onRetry: () => unawaited(_read(_photos)),
              )
            : LabelResultsScreen(
                rows: _list?.rows ?? const <FitListRowView>[],
                guessRows: _list?.guessRows ?? const <FitListRowView>[],
                unjudgedRows: _list?.unjudgedRows ?? const <FitListRowView>[],
                names: _list?.names ?? const <FitListNameView>[],
                onChoose: (name, bottle) =>
                    unawaited(_add(bottle.drink, name: name)),
                tabbed: true,
                noCardsNote: _list?.noCardsNote,
                onStartRecord: _startRecord,
                leftOut: _list?.leftOut ?? false,
                moreLabel: menu ? labelResultsMoreLabel : photoDrinksMoreLabel,
                moreIcon: menu ? AppIconAsset.camera : AppIconAsset.photoUpload,
                retakeLabel: menu
                    ? labelResultsRetakeLabel
                    : photoDrinksRetakeLabel,
                noneNote: menu ? menuDrinksNoneNote : photoDrinksNoneNote,
                onMore: () => unawaited(_more()),
                onSearch: () => unawaited(_search()),
                onClose: () => unawaited(_leave()),
                onSelect: _select,
              ),
      ),
    );
  }
}
