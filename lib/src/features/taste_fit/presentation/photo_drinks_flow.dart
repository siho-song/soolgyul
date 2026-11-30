import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/errors/error_report.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/app_icon.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_top_bar.dart';
import '../../catalog/data/catalog_drink.dart';
import '../../catalog/data/catalog_search_gateway.dart';
import '../../catalog/data/discovery_events.dart';
import '../data/fit_judgments.dart';
import '../data/label_layout.dart';
import '../data/label_photo_picker.dart';
import '../data/label_text_recognizer.dart';
import '../data/taste_fit_gateway.dart';
import '../data/taste_fit_verdict.dart';
import 'label_camera_screen.dart';
import 'label_results_screen.dart';
import 'label_scan_flow.dart'
    show
        LabelScanFlow,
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

const String photoDrinksMoreLabel = '다른 사진';
const String photoDrinksNoneNote = '술 이름이 잘 보이는 사진을 고르거나\n이름으로 검색해 보세요.';
const String menuDrinksGuide = labelCameraMenuGuide;
const String menuDrinksNoneNote = '술 이름이 잘 보이게 다시 찍거나\n이름으로 검색해 보세요.';
const String photoDrinksLeaveTitle = '결과를 닫을까요?';
const String photoDrinksLeaveBody = labelResultsLeaveBody;

/// Hands over the photos of a list, none when the member closed without
/// any; [more] when they are asked for from the list, which then stands
/// behind the camera.
typedef PhotoListPicker = Future<List<XFile>> Function({bool more});

/// [pick], which stands in for the camera with one photo at a time (tests
/// and probes), as photos of a list.
PhotoListPicker? onePhotoEach(LabelPhotoPicker? pick) => switch (pick) {
  final pick? => ({bool more = false}) async => <XFile>[?await pick()],
  null => null,
};

/// Takes photos of [list] (a menu with the camera, several at a time; a
/// cart from the album) and, when some are taken, opens the drinks they
/// name ([PhotoDrinksFlow]); completes when the reader has closed them.
/// [pickPhotos] stands in for the camera or the album.
Future<void> openPhotoDrinksFlow(
  BuildContext context, {
  required PhotoList list,
  required CatalogSearchGateway catalogSearchGateway,
  required PhotoDrinksSearch photoDrinks,
  required ListPhotoReader reader,
  required ValueChanged<TasteFitSelection> onSelect,
  PhotoListPicker? pickPhotos,
  TasteFitGateway? tasteFitGateway,
  DiscoveryEventGateway? discoveryEvents,
  FitJudgmentLog? judgments,
}) async {
  final navigator = Navigator.of(context);
  final PhotoListPicker pick =
      pickPhotos ??
      switch (list) {
        PhotoList.menu => ({bool more = false}) => shootMenu(
          navigator,
          more: more,
        ),
        PhotoList.cart => ({bool more = false}) => pickPhotoFromAlbum(),
      };
  final photos = await pick();
  if (photos.isEmpty || !context.mounted) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PhotoDrinksFlow(
        list: list,
        photos: photos,
        catalogSearchGateway: catalogSearchGateway,
        photoDrinks: photoDrinks,
        reader: reader,
        pickPhotos: pick,
        onSelect: onSelect,
        tasteFitGateway: tasteFitGateway,
        discoveryEvents: discoveryEvents,
        judgments: judgments,
      ),
    ),
  );
}

/// The home's camera: one bottle's label at a time, or a menu, as the
/// member picks over the shutter ([LabelScanFlow]). Without [photoDrinks]
/// it reads bottles only. A menu's photos go on to the drinks they name
/// ([PhotoDrinksFlow]) in the camera's place.
Future<void> openScanCamera(
  BuildContext context, {
  required CatalogSearchGateway catalogSearchGateway,
  required LabelTextRecognizer recognizer,
  required ListPhotoReader reader,
  required ValueChanged<TasteFitSelection> onSelect,
  PhotoDrinksSearch? photoDrinks,
  TasteFitGateway? tasteFitGateway,
  DiscoveryEventGateway? discoveryEvents,
  FitJudgmentLog? judgments,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (camera) => LabelScanFlow(
      catalogSearchGateway: catalogSearchGateway,
      recognizer: recognizer,
      onSelect: onSelect,
      tasteFitGateway: tasteFitGateway,
      discoveryEvents: discoveryEvents,
      judgments: judgments,
      onMenuPhotos: switch (photoDrinks) {
        final photoDrinks? => (photos) {
          // Taken before the camera's page goes.
          final navigator = Navigator.of(camera);
          navigator.pushReplacement(
            MaterialPageRoute<void>(
              fullscreenDialog: true,
              builder: (_) => PhotoDrinksFlow(
                list: PhotoList.menu,
                photos: photos,
                catalogSearchGateway: catalogSearchGateway,
                photoDrinks: photoDrinks,
                reader: reader,
                pickPhotos: ({bool more = false}) =>
                    shootMenu(navigator, more: more),
                onSelect: onSelect,
                tasteFitGateway: tasteFitGateway,
                discoveryEvents: discoveryEvents,
                judgments: judgments,
              ),
            ),
          );
        },
        null => null,
      },
    ),
  ),
);

/// The album, for a screenshot or a photo already on the phone.
Future<List<XFile>> pickPhotoFromAlbum() async {
  final photo = await ImagePicker().pickImage(source: ImageSource.gallery);
  return <XFile>[?photo];
}

/// The label camera for the pages of a menu ([MenuCamera]).
Future<List<XFile>> shootMenu(
  NavigatorState navigator, {
  bool more = false,
}) async =>
    await navigator.push<List<XFile>>(
      MaterialPageRoute<List<XFile>>(
        fullscreenDialog: true,
        builder: (_) => MenuCamera(more: more),
      ),
    ) ??
    const <XFile>[];

/// The label camera for the pages of a menu: each photo lies in the stack
/// at the left of the shutter, up to [labelCameraShotsMax], and 결과 보기
/// hands them all over. Closing with photos taken asks first.
class MenuCamera extends StatefulWidget {
  const MenuCamera({this.more = false, super.key});

  /// Opened from the list (더 찍기): the top left is the way back to it.
  final bool more;

  @override
  State<MenuCamera> createState() => _MenuCameraState();
}

class _MenuCameraState extends State<MenuCamera> {
  List<XFile> _shots = const <XFile>[];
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
/// photo's lines, the server names the catalog drinks in them, and they
/// are listed best fit first on the label camera's list, with the names no
/// drink was found for under them. 더 찍기 (a menu) or 다른 사진 (a cart)
/// adds what more photos name; 검색 adds a drink by its name. Closing the
/// list asks first.
class PhotoDrinksFlow extends StatefulWidget {
  const PhotoDrinksFlow({
    required this.list,
    required this.photos,
    required this.catalogSearchGateway,
    required this.photoDrinks,
    required this.reader,
    required this.pickPhotos,
    required this.onSelect,
    this.tasteFitGateway,
    this.discoveryEvents,
    this.judgments,
    super.key,
  });

  final PhotoList list;

  /// The photos read first, oldest first.
  final List<XFile> photos;
  final CatalogSearchGateway catalogSearchGateway;
  final PhotoDrinksSearch photoDrinks;
  final ListPhotoReader reader;
  final PhotoListPicker pickPhotos;

  /// Opens a listed drink's fit page.
  final ValueChanged<TasteFitSelection> onSelect;
  final TasteFitGateway? tasteFitGateway;

  final DiscoveryEventGateway? discoveryEvents;

  /// Keeps the list on 최근 스캔한 술 as it grows; `null` keeps nothing.
  final FitJudgmentLog? judgments;

  @override
  State<PhotoDrinksFlow> createState() => _PhotoDrinksFlowState();
}

class _PhotoDrinksFlowState extends State<PhotoDrinksFlow> {
  /// The photos being read, oldest first.
  late List<XFile> _photos = widget.photos;

  /// How many of [_photos] the phone has read.
  int _readCount = 0;
  bool _reading = true;
  bool _failed = false;

  /// Whether a list stands behind the reading (다른 사진).
  bool _listed = false;

  List<CatalogDrink> _finds = const <CatalogDrink>[];
  TasteFitResponse? _fit;

  /// Goes up with every reading, so a reading left behind lists nothing.
  int _run = 0;

  /// This judgment on 최근 스캔한 술.
  late final FitJudgmentRecord? _judgment = widget.judgments?.start(
    widget.list == PhotoList.menu
        ? FitJudgmentSource.menu
        : FitJudgmentSource.album,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_read(_photos));
  }

  bool _current(int run) => mounted && run == _run;

  /// Reads [photos] and lists what they name, in the order taken. The
  /// phone reads one photo at a time; each is sent to the server as soon
  /// as it is read.
  Future<void> _read(List<XFile> photos) async {
    final run = ++_run;
    setState(() {
      _photos = photos;
      _readCount = 0;
      _reading = true;
      _failed = false;
    });
    try {
      final asked = <Future<PhotoDrinks>>[];
      for (final photo in photos) {
        final lines = await _lines(photo);
        if (!_current(run)) return;
        setState(() => _readCount += 1);
        // Its failure waits for the others to be read before it is told.
        asked.add(_named(lines)..ignore());
      }
      final named = await Future.wait(asked);
      if (!_current(run)) return;
      final added = await _known(<CatalogDrink>[
        for (final one in named) ...one.found,
      ]);
      if (!_current(run)) return;
      if (added == null) {
        setState(() => _failed = true);
        return;
      }
      setState(() {
        _add(added);
        _listed = true;
        _reading = false;
      });
    } on PhotoDrinksException {
      if (_current(run)) setState(() => _failed = true);
    } catch (error, stack) {
      reportError(error, stack, where: 'photo drinks');
      if (_current(run)) setState(() => _failed = true);
    }
  }

  Future<List<ReadLine>> _lines(XFile photo) async {
    try {
      return await widget.reader.readList(photo.path);
    } on LabelTextRecognitionException {
      // A photo that cannot be read names no drink.
      return const <ReadLine>[];
    }
  }

  Future<PhotoDrinks> _named(List<ReadLine> lines) async {
    if (lines.isEmpty) {
      return const PhotoDrinks(found: <CatalogDrink>[], missed: <String>[]);
    }
    return widget.photoDrinks.drinksOnPhoto(<PhotoLine>[
      for (final line in lines)
        (text: line.text, left: line.left, top: line.top),
    ], widget.list);
  }

  /// The drinks of [drinks] not listed yet with their verdicts; `null`
  /// when the verdicts did not come.
  Future<({List<CatalogDrink> drinks, TasteFitResponse? fit})?> _known(
    List<CatalogDrink> drinks,
  ) async {
    final listed = <String>{for (final drink in _finds) drink.id};
    final added = <CatalogDrink>[
      for (final drink in drinks)
        if (listed.add(drink.id)) drink,
    ];
    final ids = <String>[for (final drink in added) drink.id];
    if (ids.isEmpty) return (drinks: added, fit: null);
    TasteFitResponse? fit;
    if (widget.tasteFitGateway case final gateway?) {
      try {
        fit = await gateway.judge(ids);
      } on TasteFitGatewayException {
        return null;
      }
    }
    return (drinks: added, fit: fit);
  }

  /// Puts [known] at the end of the list; called while the state is set.
  void _add(({List<CatalogDrink> drinks, TasteFitResponse? fit}) known) {
    _finds = <CatalogDrink>[..._finds, ...known.drinks];
    if (known.fit case final judged?) {
      _fit = TasteFitResponse(
        hasCards: judged.hasCards,
        verdicts: Map<String, TasteFitVerdict>.unmodifiable(
          <String, TasteFitVerdict>{...?_fit?.verdicts, ...judged.verdicts},
        ),
      );
    }
    _judgment?.keep(_finds, _fit);
  }

  Future<void> _more() async {
    final photos = await widget.pickPhotos(more: true);
    if (photos.isEmpty || !mounted) return;
    await _read(photos);
  }

  void _select(CatalogDrink drink) {
    final fit = _fit;
    widget.discoveryEvents?.record(
      DiscoveryEvent.fitView,
      DiscoverySurface.tasteFit,
      drinkId: drink.id,
    );
    widget.onSelect((
      drink: drink,
      verdict: fit?.verdictFor(drink.id),
      hasCards: fit?.hasCards ?? true,
      judged: fit != null,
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
            ),
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    final drink = chosen.drink;
    if (_finds.any((find) => find.id == drink.id)) {
      showAppSnackBar(context, labelSearchListedNotice);
      return;
    }
    final known = await _known(<CatalogDrink>[drink]);
    if (!mounted) return;
    if (known == null) {
      showAppSnackBar(context, tasteFitJudgeFailedMessage);
      return;
    }
    setState(() => _add(known));
    showAppSnackBar(context, labelSearchAddedNotice(drink.displayName));
  }

  Future<void> _leave() async {
    final leave = await showAppDialog<bool>(
      context: context,
      builder: (context) => AppDialogBody(
        title: photoDrinksLeaveTitle,
        body: photoDrinksLeaveBody,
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
    if ((leave ?? false) && mounted) Navigator.of(context).pop();
  }

  /// From the reading back to the list, or out when there is none yet.
  void _backFromReading() {
    _run += 1;
    if (!_listed) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _reading = false;
      _failed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final menu = widget.list == PhotoList.menu;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_reading) {
          _backFromReading();
        } else {
          unawaited(_leave());
        }
      },
      child: _reading
          ? LabelReadingScreen(
              shots: _photos,
              read: _photos.length > 1 ? _readCount : null,
              failed: _failed,
              onBack: _backFromReading,
              onRetry: () => unawaited(_read(_photos)),
            )
          : LabelResultsScreen(
              finds: _finds,
              fit: _fit,
              moreLabel: menu ? labelResultsMoreLabel : photoDrinksMoreLabel,
              moreIcon: menu ? AppIconAsset.camera : AppIconAsset.photoUpload,
              noneNote: menu ? menuDrinksNoneNote : photoDrinksNoneNote,
              onMore: () => unawaited(_more()),
              onSearch: () => unawaited(_search()),
              onClose: () => unawaited(_leave()),
              onSelect: _select,
            ),
    );
  }
}
