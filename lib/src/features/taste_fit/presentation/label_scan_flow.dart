import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/analytics.dart';
import '../../../core/errors/error_report.dart';
import '../../../core/format/korean_particles.dart';
import '../../../core/ids.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_dialog.dart';
import '../../../widgets/app_snack_bar.dart';
import '../../../widgets/app_top_bar.dart';
import '../../../widgets/edge_swipe_back.dart';
import '../../catalog/data/catalog_search_gateway.dart';
import '../../catalog/data/discovery_events.dart';
import '../data/fit_judgments.dart';
import '../data/label_photo_finder.dart';
import '../data/label_text_recognizer.dart';
import '../data/taste_fit_gateway.dart';
import 'label_camera_screen.dart';
import 'label_results_screen.dart';
import 'taste_fit_search_screen.dart';
import 'widgets/label_reading_screen.dart';
import 'widgets/label_shots_review_screen.dart';
import 'widgets/scan_photo_consent.dart';

/// How long after the list is asked for it opens with the photos answered
/// by then, the rest still being checked; and how long after the asking a
/// photo's answer may still join it.
const Duration labelListWait = Duration(seconds: 3);
const Duration labelLateWait = Duration(seconds: 15);

const String labelCameraLeaveTitle = '촬영을 닫을까요?';
const String labelCameraLeaveBody = '닫으면 이 화면의 사진 목록이 비워져요.';
const String labelCameraStayLabel = '계속 찍기';
const String labelResultsLeaveTitle = '결과를 닫을까요?';
const String labelResultsLeaveBody = '찾은 술은 홈의 최근 스캔한 술에서 다시 볼 수 있어요.';
const String labelResultsStayLabel = '계속 보기';
const String labelLeaveLabel = '닫기';
const String labelSearchTitle = '내게 맞는 술 찾기';
const String labelSearchListedNotice = '이미 목록에 있어요.';
String labelSearchAddedNotice(String name) =>
    '$name${endsOnConsonant(name) ? '을' : '를'} 목록에 넣었어요.';

enum _Stage { camera, reading, results }

/// Counts a member leaving the finding of drinks by photo, so the counts
/// show where they give up: [kind] is what the photos were of (`bottle`,
/// `menu`, `cart`), [stage] where they left (`camera`, `reading`,
/// `results`), [photos] how many were taken and not read yet, [found] how
/// many drinks the list held (0 is 찾지 못했어요), and [opened] how many of
/// them were opened.
void countPhotoFindLeft(
  Analytics analytics, {
  required String kind,
  required String stage,
  int photos = 0,
  int? found,
  int opened = 0,
}) => analytics.event('photo_find_left', <String, Object>{
  'kind': kind,
  'stage': stage,
  'photos': photos,
  'found': ?found,
  'opened': opened,
});

/// Finding drinks by their labels, from the camera to the list: photos are
/// taken one after another and read on the phone as they are taken; when
/// the list is asked for, each photo still there goes to the server once,
/// which finds its drink, checks it and adds it to this judgment's list,
/// and answers the whole list. A photo whose answer is slow does not hold
/// the others back: the list opens without it, says how many bottles are
/// still being checked, and takes the newer list when the answer comes.
/// From the list 더 찍기 returns to the camera with an empty stack and adds
/// what the new photos show; 검색 adds a drink by its name. Closing the
/// camera with photos taken, or the list, asks first.
class LabelScanFlow extends StatefulWidget {
  const LabelScanFlow({
    required this.catalogSearchGateway,
    required this.recognizer,
    required this.judgments,
    required this.onSelect,
    this.tasteFitGateway,
    this.discoveryEvents,
    this.onMenuPhotos,
    this.startOnMenu = false,
    this.onStartRecord,
    this.analytics = const NoAnalytics(),
    super.key,
  });

  /// 기록하기 on the list of a member without a card: starts their first
  /// record once this page has closed. `null` shows no button.
  final VoidCallback? onStartRecord;

  /// The name search of 검색.
  final CatalogSearchGateway catalogSearchGateway;
  final LabelTextRecognizer recognizer;

  /// Takes a menu's photos on to their drinks. With it the camera offers
  /// 술병 and 메뉴판 over the shutter until its first list; `null` reads
  /// bottles only.
  final ValueChanged<List<XFile>>? onMenuPhotos;

  /// Opens on 메뉴판 instead of 술병.
  final bool startOnMenu;

  /// Opens a listed drink's fit page.
  final ValueChanged<TasteFitSelection> onSelect;

  /// The fit check of 검색's own list.
  final TasteFitGateway? tasteFitGateway;

  final DiscoveryEventGateway? discoveryEvents;

  /// Counts where the member leaves ([countPhotoFindLeft]).
  final Analytics analytics;

  /// The judgment's list, held by the server, which 최근 스캔한 술 shows.
  final FitJudgmentLog judgments;

  @override
  State<LabelScanFlow> createState() => LabelScanFlowState();
}

/// What sending one photo came to: the list after it (`null` when the
/// photo read nothing to send), or that sending failed ([failed]) or
/// something broke, with what it failed with.
typedef _Sent = ({FitListView? list, bool failed, bool broke, Object? error});

/// One photo being read on the phone, and then sent.
class _Looking {
  /// Whether the phone has read it.
  bool read = false;

  /// What was read, with the one bottle's photo; `null` when the photo
  /// could not be read ([broke] when for no ordinary reason).
  late final Future<LabelPhotoRead?> photoRead;
  bool broke = false;

  /// What reading it broke on; null when it did not.
  Object? error;

  /// The photo's answer, once sent; a failed sending is let go, so it is
  /// sent again when the list is asked for again.
  Future<_Sent>? sent;
}

@visibleForTesting
class LabelScanFlowState extends State<LabelScanFlow> {
  _Stage _stage = _Stage.camera;
  late final _consent = ScanPhotoConsent(
    FitJudgmentSource.bottle,
    widget.recognizer,
  );

  /// The id this judgment's list is kept under.
  final String _judgmentId = createUuidV4();

  /// Whether any photo gave words to look for, and whether the server
  /// answered one of them. An empty list after an answer means the catalog
  /// does not carry the drink yet; with no words at all, the label was not
  /// read; words with no answer in time say only that nothing was found.
  bool _readAny = false;
  bool _answeredAny = false;

  /// What the camera reads now. Menu photos are only taken here: they go
  /// to [LabelScanFlow.onMenuPhotos] whole.
  late LabelCameraMode _mode = widget.startOnMenu
      ? LabelCameraMode.menu
      : LabelCameraMode.bottle;

  /// The photos taken and not listed yet, oldest first.
  List<XFile> _shots = const <XFile>[];
  bool _reviewing = false;

  /// What was wrong with the last photo taken.
  String? _notice;

  /// Each photo's bottles inside what the viewfinder showed, being found
  /// from the moment it is taken, when it shows several: the one nearest
  /// the middle is read. `null` when the phone could not look for them,
  /// and the photo is read whole.
  final Map<String, Future<List<BottleBox>?>> _bottles =
      <String, Future<List<BottleBox>?>>{};

  /// Each photo, read on the phone from the moment it is taken, one at a
  /// time ([_phoneRead] ends with the last one asked for), so most of the
  /// reading is over when the member asks for the list. A photo leaves the
  /// phone only then: one taken out before that is never sent.
  final Map<String, _Looking> _looking = <String, _Looking>{};
  Future<void> _phoneRead = Future<void>.value();

  /// The photos whose answer the open list still waits for.
  final Set<String> _checked = <String>{};
  final Set<Timer> _timers = <Timer>{};

  /// The judgment's list as the server last answered it.
  FitListView? _list;

  /// Whether a list stands behind the camera (더 찍기).
  bool _listed = false;

  /// How many listed drinks the member opened.
  int _opened = 0;

  /// How many of the photos being read the phone has read.
  int get _readCount =>
      _shots.where((shot) => _looking[shot.path]?.read ?? false).length;
  bool _failed = false;

  /// What the reading failed with, which says whether the connection did.
  Object? _failure;

  /// Goes up with every reading, so a reading left behind lists nothing.
  int _run = 0;

  @override
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    super.dispose();
  }

  /// Calls [then] after [wait], unless the screen is gone by then.
  Timer _after(Duration wait, VoidCallback then) {
    late final Timer timer;
    timer = Timer(wait, () {
      _timers.remove(timer);
      then();
    });
    _timers.add(timer);
    return timer;
  }

  /// Adds a photo as the camera would.
  @visibleForTesting
  void addShot(LabelShot shot) => _shot(shot);

  void _shot(LabelShot shot) {
    if (_shots.length >= labelCameraShotsMax) return;
    if (_mode == LabelCameraMode.menu) {
      setState(() {
        _shots = <XFile>[..._shots, shot.file];
        _notice = null;
      });
      return;
    }
    final path = shot.file.path;
    _bottles[path] = _findBottles(shot);
    _looking[path] = _look(path);
    setState(() {
      _shots = <XFile>[..._shots, shot.file];
      _notice = null;
    });
    unawaited(
      _bottles[path]!.then((bottles) {
        if (!mounted || bottles == null || bottles.length < 2) return;
        if (_shots.lastOrNull?.path != path) return;
        setState(() => _notice = labelCameraSeveralHint);
      }),
    );
  }

  Future<List<BottleBox>?> _findBottles(LabelShot shot) async {
    final LabelBottleReader reader;
    if (widget.recognizer case final LabelBottleReader found) {
      reader = found;
    } else {
      return null;
    }
    try {
      final bottles = await reader.findBottles(shot.file.path);
      return <BottleBox>[
        for (final bottle in bottles)
          if (shot.shown.contains(
            Offset(
              (bottle.left + bottle.right) / 2,
              (bottle.top + bottle.bottom) / 2,
            ),
          ))
            bottle,
      ];
    } on LabelTextRecognitionException {
      return null;
    }
  }

  /// Starts reading the photo at [path] on the phone, after the photos
  /// taken before it are read.
  _Looking _look(String path) {
    final looking = _Looking();
    final before = _phoneRead;
    final read = Completer<void>();
    _phoneRead = read.future;
    final bottles = _bottles[path] ?? Future<List<BottleBox>?>.value();
    looking.photoRead = () async {
      try {
        final found = await bottles;
        await before;
        return await const LabelPhotoReader().read(
          widget.recognizer,
          path,
          current: () => mounted && identical(_looking[path], looking),
          bottles: found,
        );
      } on LabelTextRecognitionException {
        // A photo that cannot be read shows no drink.
        return null;
      } catch (error, stack) {
        reportError(error, stack, where: 'label scan');
        looking.broke = true;
        looking.error = error;
        return null;
      } finally {
        if (!read.isCompleted) read.complete();
        looking.read = true;
        if (mounted && _stage == _Stage.reading) setState(() {});
      }
    }();
    return looking;
  }

  /// Sends what [looking] read to the server, once however often the list
  /// is asked for; a failed sending is tried again the next time.
  Future<_Sent> _send(_Looking looking, XFile shot) =>
      looking.sent ??= () async {
        final read = await looking.photoRead;
        if (looking.broke) {
          return (list: null, failed: false, broke: true, error: looking.error);
        }
        final scanPhoto = await _consent.encode(shot);
        if (read == null || read.lines.isEmpty) {
          shareUnreadableScan(widget.catalogSearchGateway, scanPhoto);
          return (list: null, failed: false, broke: false, error: null);
        }
        _readAny = true;
        try {
          final list = await widget.judgments.addLabel(
            _judgmentId,
            read.wire,
            cut: read.cut,
            photo: await read.bottlePhoto,
            photoVector: await read.bottleVector,
            scanPhoto: scanPhoto,
          );
          _answeredAny = true;
          return (list: list, failed: false, broke: false, error: null);
        } on FitListException catch (error) {
          looking.sent = null;
          return (list: null, failed: true, broke: false, error: error);
        } catch (error, stack) {
          looking.sent = null;
          reportError(error, stack, where: 'label scan');
          return (list: null, failed: false, broke: true, error: error);
        }
      }();

  void _forget(Iterable<String> paths) {
    for (final path in paths) {
      _bottles.remove(path);
      _looking.remove(path);
    }
  }

  void _deleteShot(XFile shot) {
    _forget(<String>[shot.path]);
    setState(() {
      _shots = <XFile>[
        for (final other in _shots)
          if (other.path != shot.path) other,
      ];
      _notice = null;
      // The last photo gone, there is nothing to look at.
      if (_shots.isEmpty) _reviewing = false;
    });
  }

  bool _current(int run) => mounted && run == _run;

  /// Takes [list] when it is newer than the one held; called while the
  /// state is set.
  void _take(FitListView? list) {
    if (list == null) return;
    _list = _list?.newer(list) ?? list;
  }

  /// Sends the photos taken and lists what the server answers: when every
  /// photo is answered within [labelListWait], and otherwise with the ones
  /// answered by then, the rest joining as their answers come.
  Future<void> _read() async {
    final shots = _shots;
    if (shots.isEmpty) return;
    final run = ++_run;
    setState(() {
      _stage = _Stage.reading;
      _reviewing = false;
      _failed = false;
      _failure = null;
    });
    try {
      await _consent.ask(context, shots);
      if (!_current(run)) return;
      final answers = <Future<_Sent>>[
        for (final shot in shots) _send(_looking[shot.path]!, shot),
      ];
      final answered = List<_Sent?>.filled(shots.length, null);
      for (final (index, answer) in answers.indexed) {
        unawaited(answer.then((sent) => answered[index] = sent));
      }
      final opens = Completer<void>();
      final waited = _after(labelListWait, () {
        if (!opens.isCompleted) opens.complete();
      });
      final late = Stopwatch()..start();
      unawaited(
        Future.wait(answers).then((_) {
          waited.cancel();
          _timers.remove(waited);
          if (!opens.isCompleted) opens.complete();
        }),
      );
      await opens.future;
      if (!_current(run)) return;
      final sent = answered.nonNulls.toList();
      if (sent.any((one) => one.broke) ||
          (sent.length == shots.length && sent.every((one) => one.failed))) {
        setState(
          () => _fail(
            sent.firstWhere((one) => one.broke, orElse: () => sent.first).error,
          ),
        );
        return;
      }
      final slow = <String>[
        for (final (index, shot) in shots.indexed)
          if (answered[index] == null) shot.path,
      ];
      for (final (index, shot) in shots.indexed) {
        if (answered[index] != null) continue;
        _checked.add(shot.path);
        unawaited(_listLate(shot.path, answers[index]));
      }
      if (slow.isNotEmpty) {
        _after(labelLateWait - late.elapsed, () => _giveUp(slow));
      }
      // A photo still being checked is read on.
      _forget(<String>[
        for (final shot in shots)
          if (!_checked.contains(shot.path)) shot.path,
      ]);
      setState(() {
        for (final one in sent) {
          _take(one.list);
        }
        _shots = const <XFile>[];
        _notice = null;
        _listed = true;
        _stage = _Stage.results;
      });
    } catch (error, stack) {
      reportError(error, stack, where: 'label scan');
      if (_current(run)) setState(() => _fail(error));
    }
  }

  /// The reading stopped on [error]; called while the state is set.
  void _fail(Object? error) {
    _failed = true;
    _failure = error;
  }

  /// Takes the list a photo answered after the list opened, unless its
  /// time was over first ([_giveUp]).
  Future<void> _listLate(String path, Future<_Sent> answer) async {
    final sent = await answer;
    if (!mounted || !_checked.contains(path)) return;
    _forget(<String>[path]);
    setState(() {
      _checked.remove(path);
      _take(sent.list);
    });
  }

  /// Stops waiting for the answers of the photos at [paths].
  void _giveUp(List<String> paths) {
    if (!mounted || !paths.any(_checked.contains)) return;
    _forget(paths);
    setState(() => paths.forEach(_checked.remove));
  }

  /// From the reading back to the camera, the photos kept.
  void _backToCamera() {
    _run += 1;
    setState(() {
      _stage = _Stage.camera;
      _failed = false;
      _failure = null;
    });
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

  /// The name search over the list: the drink chosen there joins the list
  /// at its place by fit; leaving it adds nothing.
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
                _more();
              },
            ),
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    final drink = chosen.drink;
    if (_list?.holds(drink.id) ?? false) {
      showAppSnackBar(context, labelSearchListedNotice);
      return;
    }
    final FitListView list;
    try {
      list = await widget.judgments.addDrink(
        _judgmentId,
        FitJudgmentSource.bottle,
        drink.id,
      );
    } on FitListException {
      if (mounted) showAppSnackBar(context, tasteFitJudgeFailedMessage);
      return;
    }
    if (!mounted) return;
    setState(() => _take(list));
    showAppSnackBar(context, labelSearchAddedNotice(drink.displayName));
  }

  void _more() => setState(() => _stage = _Stage.camera);

  Future<bool> _ask({
    required String title,
    required String? body,
    required String stay,
  }) async {
    final leave = await showAppDialog<bool>(
      context: context,
      builder: (context) => AppDialogBody(
        title: title,
        body: body,
        actions: <Widget>[
          AppButton(
            label: stay,
            onPressed: () => Navigator.of(context).pop(false),
            variant: AppButtonVariant.neutral,
            size: AppButtonSize.popup,
          ),
          AppButton(
            key: const ValueKey<String>('label-leave'),
            label: labelLeaveLabel,
            onPressed: () => Navigator.of(context).pop(true),
            size: AppButtonSize.popup,
          ),
        ],
      ),
    );
    return leave ?? false;
  }

  /// The camera's top left, and the system back on it: photos taken and
  /// not read are asked about once before they are dropped.
  Future<void> _leaveCamera() async {
    if (_shots.isNotEmpty &&
        !await _ask(
          title: labelCameraLeaveTitle,
          body: labelCameraLeaveBody,
          stay: labelCameraStayLabel,
        )) {
      return;
    }
    if (!mounted) return;
    if (!_listed) {
      countPhotoFindLeft(
        widget.analytics,
        kind: _mode.name,
        stage: 'camera',
        photos: _shots.length,
      );
      Navigator.of(context).pop();
      return;
    }
    // The photos the list still waits for are read on.
    _forget(<String>[for (final shot in _shots) shot.path]);
    setState(() {
      _shots = const <XFile>[];
      _notice = null;
      _stage = _Stage.results;
    });
  }

  Future<void> _leaveResults() async {
    if (!await _ask(
      title: labelResultsLeaveTitle,
      // Only a list kept on 최근 스캔한 술 can be seen there again.
      body: (_list?.all.isNotEmpty ?? false) ? labelResultsLeaveBody : null,
      stay: labelResultsStayLabel,
    )) {
      return;
    }
    if (mounted) _closeResults();
  }

  void _closeResults() {
    countPhotoFindLeft(
      widget.analytics,
      kind: LabelCameraMode.bottle.name,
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
      _closeResults();
      start();
    },
    null => null,
  };

  /// The system back.
  void _back() {
    if (_reviewing) {
      setState(() => _reviewing = false);
      return;
    }
    switch (_stage) {
      case _Stage.camera:
        unawaited(_leaveCamera());
      case _Stage.reading:
        _backToCamera();
      case _Stage.results:
        unawaited(_leaveResults());
    }
  }

  /// The iPhone's swipe from the left edge, as the system back, on the
  /// reading and the list; the camera takes none, so no photo is lost to a
  /// swipe meant for the shutter.
  Widget _edgeBack(Widget page) => EdgeSwipeBack(
    enabled: !kIsWeb && Theme.of(context).platform == TargetPlatform.iOS,
    onBack: _back,
    child: page,
  );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: switch (_stage) {
        _Stage.camera => Stack(
          fit: StackFit.expand,
          children: <Widget>[
            LabelCameraScreen(
              shots: _shots,
              notice: _notice,
              guide: _mode == LabelCameraMode.menu
                  ? labelCameraMenuGuide
                  : labelCameraGuide,
              // The modes stand until the first list: from it, 더 찍기
              // adds bottles to it.
              mode: widget.onMenuPhotos == null || _listed ? null : _mode,
              onMode: _shots.isEmpty
                  ? (mode) => setState(() {
                      _mode = mode;
                      _notice = null;
                    })
                  : null,
              onShot: _shot,
              onClose: () => unawaited(_leaveCamera()),
              onBackToResults: _listed ? () => unawaited(_leaveCamera()) : null,
              onReviewShots: () => setState(() => _reviewing = true),
              onResults: switch ((_mode, widget.onMenuPhotos)) {
                (LabelCameraMode.menu, final menu?) => () => menu(_shots),
                _ => () => unawaited(_read()),
              },
            ),
            // Over the camera, which stays up under it for the next shot.
            if (_reviewing)
              LabelShotsReviewScreen(
                shots: _shots,
                onDelete: _deleteShot,
                onClose: () => setState(() => _reviewing = false),
              ),
          ],
        ),
        _Stage.reading => _edgeBack(
          LabelReadingScreen(
            shots: _shots,
            read: _readCount,
            failed: _failed,
            failure: _failure,
            onBack: _backToCamera,
            onRetry: () => unawaited(_read()),
          ),
        ),
        _Stage.results => _edgeBack(
          LabelResultsScreen(
            rows: _list?.rows ?? const <FitListRowView>[],
            guessRows: _list?.guessRows ?? const <FitListRowView>[],
            unjudgedRows: _list?.unjudgedRows ?? const <FitListRowView>[],
            tabbed: true,
            noCardsNote: _list?.noCardsNote,
            onStartRecord: _startRecord,
            leftOut: _list?.leftOut ?? false,
            checking: _checked.length,
            onMore: _more,
            onSearch: () => unawaited(_search()),
            onClose: () => unawaited(_leaveResults()),
            onSelect: _select,
            noneTitle: _answeredAny
                ? labelResultsPreparingTitle
                : _readAny
                ? labelResultsNoneTitle
                : labelResultsUnreadTitle,
            noneNote: _answeredAny
                ? labelResultsPreparingNote
                : _readAny
                ? labelResultsNoneNote
                : labelResultsUnreadNote,
          ),
        ),
      },
    );
  }
}
