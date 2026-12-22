import 'package:flutter/foundation.dart';

import '../../../core/contract/api.g.dart';
import '../../../core/errors/connection_failure.dart';
import '../../catalog/data/catalog_drink.dart';

export '../../../core/contract/api.g.dart'
    show
        FitJudgmentSource,
        FitListGroup,
        LabelLine,
        PhotoLine,
        PhotoList,
        PhotoVector,
        ScanPhoto;

/// Where the photos of a judgment came from, as a list names it: a
/// bottle's label through the label camera, a menu through the menu
/// camera, or a photo from the album.
extension FitJudgmentSourceLabel on FitJudgmentSource {
  String get label => switch (this) {
    FitJudgmentSource.bottle => '술병',
    FitJudgmentSource.menu => '메뉴판',
    FitJudgmentSource.album => '앨범',
    FitJudgmentSource.unknown => '사진',
  };
}

/// One camera or album judgment: the drinks it found, in the order found.
class FitJudgment {
  const FitJudgment({
    required this.id,
    required this.source,
    required this.judgedAt,
    required this.drinks,
  });

  final String id;
  final FitJudgmentSource source;
  final DateTime judgedAt;
  final List<CatalogDrink> drinks;
}

class FitJudgmentsPage {
  const FitJudgmentsPage({required this.judgments, required this.total});
  final List<FitJudgment> judgments;
  final int total;
}

/// How a photo from the album reads as a photo of one bottle: what the
/// camera's list is sent of a shot ([FitJudgments.addLabel]).
typedef BottleOfPhoto = ({
  List<LabelLine> lines,
  bool cut,
  Uint8List? photo,
  PhotoVector? photoVector,
});

/// 최근 스캔한 술, kept on the account: the saved drinks gateway carries it,
/// as one more list of the member's bottles.
abstract interface class FitJudgments {
  /// Newest first; [source] keeps one kind.
  Future<FitJudgmentsPage> judgments({
    FitJudgmentSource? source,
    int offset = 0,
    int limit = 20,
  });

  /// Adds the drink the bottle a label was read off shows to the camera
  /// judgment [judgmentId], made when it is new; the list after. The server
  /// finds the drink, checks it against [photo] and keeps it only when
  /// sure. With [photoVector], the photo as the phone's picture model read
  /// it, the check also takes in the drinks whose catalog photo looks like
  /// the bottle.
  Future<FitListView> addLabel(
    String judgmentId,
    List<LabelLine> lines, {
    required bool cut,
    Uint8List? photo,
    PhotoVector? photoVector,
    ScanPhoto? scanPhoto,
  });

  /// Adds the drinks a photo of a list of them names to the judgment
  /// [judgmentId]; the list after. A photo from the album may be of a
  /// bottle instead: sent with how it reads as one ([bottle]), the server
  /// tells which it is and finds a bottle as [addLabel] does.
  Future<FitListView> addPhoto(
    String judgmentId,
    PhotoList kind,
    List<PhotoLine> lines, {
    BottleOfPhoto? bottle,
    ScanPhoto? scanPhoto,
  });

  /// Adds a drink picked by name to the judgment [judgmentId]; the list
  /// after. With [name], the drink is told as the bottle of that name on
  /// the list: the name leaves, and the bottle picked for it with it when
  /// that was another one.
  Future<FitListView> addDrink(
    String judgmentId,
    FitJudgmentSource source,
    String drinkId, {
    String? name,
  });

  /// The judgment [judgmentId] as the cards stand now.
  Future<FitListView> list(String judgmentId);

  Future<void> deleteJudgments(List<String> judgmentIds);

  Future<void> clearJudgments();
}

/// One drink of a judgment's list with how it fits the member.
class FitListRowView {
  const FitListRowView({required this.drink, required this.verdict});

  final CatalogDrink drink;
  final TasteFitVerdict verdict;
}

/// A name a menu printed that several bottles go by ("맥켈란 12y"), placed
/// by the server. With [picked], a drink of the list was picked for it:
/// that drink is listed as any other and wears the name on its row.
/// Without, the name is a row of its own under [group], after the first
/// [above] of its drinks; under 확인 or 추측 its bottles all wear one face.
/// The member tells which bottle it is by adding that bottle to the list
/// under the name, and the name leaves.
class FitListNameView {
  const FitListNameView({
    required this.name,
    required this.bottles,
    required this.group,
    required this.above,
    this.picked,
  });

  /// The name as the menu printed it.
  final String name;

  /// The bottles it may be, each with how it fits the member.
  final List<FitListRowView> bottles;
  final FitListGroup group;
  final int above;

  /// The id of the list's drink picked for the name; `null` for none.
  final String? picked;
}

/// A judgment's list as the server shows it: the drinks with a face, best
/// fit first; those guessed from other kinds; those neither judged nor
/// guessed; the names several bottles go by; and whether drinks were found
/// that [rows] leave out.
class FitListView {
  const FitListView({
    required this.judgmentId,
    required this.revision,
    required this.hasCards,
    required this.noCardsNote,
    required this.rows,
    required this.leftOut,
    this.guessRows = const <FitListRowView>[],
    this.unjudgedRows = const <FitListRowView>[],
    this.names = const <FitListNameView>[],
  });

  /// The contract's list, each drink as the app shows it by [drinkOf].
  factory FitListView.of(
    FitList list,
    CatalogDrink Function(Drink drink) drinkOf,
  ) => FitListView(
    judgmentId: list.judgmentId,
    revision: list.revision,
    hasCards: list.hasCards,
    noCardsNote: list.noCardsNote,
    rows: _views(list.rows, drinkOf),
    guessRows: _views(list.guessRows ?? const <FitListRow>[], drinkOf),
    unjudgedRows: _views(list.unjudgedRows ?? const <FitListRow>[], drinkOf),
    leftOut: list.leftOut,
    names: List<FitListNameView>.unmodifiable(<FitListNameView>[
      for (final name in list.names ?? const <FitListName>[])
        FitListNameView(
          name: name.name,
          bottles: _views(name.bottles, drinkOf),
          group: name.group,
          above: name.above,
          picked: name.picked,
        ),
    ]),
  );

  static List<FitListRowView> _views(
    List<FitListRow> rows,
    CatalogDrink Function(Drink drink) drinkOf,
  ) => List<FitListRowView>.unmodifiable(<FitListRowView>[
    for (final row in rows)
      FitListRowView(drink: drinkOf(row.drink), verdict: row.verdict),
  ]);

  final String judgmentId;

  /// Goes up with every change; of two answers about one list, the higher
  /// is the newer.
  final int revision;
  final bool hasCards;

  /// Said in place of a verdict while the member has no card.
  final String? noCardsNote;
  final List<FitListRowView> rows;

  /// Guessed from the member's records of other kinds; empty from a server
  /// older than these lists.
  final List<FitListRowView> guessRows;

  /// Neither judged nor guessed.
  final List<FitListRowView> unjudgedRows;

  /// The names several bottles go by; empty from a server older than them.
  final List<FitListNameView> names;

  /// Drinks were found that [rows] do not show.
  final bool leftOut;

  /// Every drink of the list, of the three groups.
  List<FitListRowView> get all => <FitListRowView>[
    ...rows,
    ...guessRows,
    ...unjudgedRows,
  ];

  bool holds(String drinkId) => all.any((row) => row.drink.id == drinkId);

  /// The newer of this and [other].
  FitListView newer(FitListView? other) =>
      other != null && other.revision > revision ? other : this;
}

/// A list's question failed: refused ([code]) or never answered ([cause]).
class FitListException implements Exception, RewordedFailure {
  const FitListException({this.code, this.cause});

  final String? code;

  @override
  final Object? cause;
}

/// The member's judgments as the screens share them: [changes] goes up
/// whenever one is kept, grown, taken out or all are cleared, so a list on
/// screen loads again.
class FitJudgmentLog {
  FitJudgmentLog(this.gateway);

  final FitJudgments gateway;
  final ValueNotifier<int> changes = ValueNotifier<int>(0);

  /// The newest judgments the home last read ([readLatest]), so the home
  /// draws them at once; `null` before any read.
  List<FitJudgment>? latest;

  /// Reads the newest [limit] judgments, as the home shows them, and
  /// remembers them.
  Future<List<FitJudgment>> readLatest(int limit) async =>
      latest = (await gateway.judgments(limit: limit)).judgments;

  /// Adds what a bottle's label shows to [judgmentId]; see
  /// [FitJudgments.addLabel].
  Future<FitListView> addLabel(
    String judgmentId,
    List<LabelLine> lines, {
    required bool cut,
    Uint8List? photo,
    PhotoVector? photoVector,
    ScanPhoto? scanPhoto,
  }) => _kept(
    gateway.addLabel(
      judgmentId,
      lines,
      cut: cut,
      photo: photo,
      photoVector: photoVector,
      scanPhoto: scanPhoto,
    ),
  );

  Future<FitListView> addPhoto(
    String judgmentId,
    PhotoList kind,
    List<PhotoLine> lines, {
    BottleOfPhoto? bottle,
    ScanPhoto? scanPhoto,
  }) => _kept(
    gateway.addPhoto(
      judgmentId,
      kind,
      lines,
      bottle: bottle,
      scanPhoto: scanPhoto,
    ),
  );

  Future<FitListView> addDrink(
    String judgmentId,
    FitJudgmentSource source,
    String drinkId, {
    String? name,
  }) => _kept(gateway.addDrink(judgmentId, source, drinkId, name: name));

  Future<FitListView> list(String judgmentId) => gateway.list(judgmentId);

  Future<FitListView> _kept(Future<FitListView> asked) async {
    final list = await asked;
    if (list.rows.isNotEmpty) changes.value++;
    return list;
  }

  Future<void> delete(List<String> judgmentIds) async {
    await gateway.deleteJudgments(judgmentIds);
    changes.value++;
  }

  Future<void> clear() async {
    await gateway.clearJudgments();
    changes.value++;
  }

  /// Lists on screen load again, for judgments kept or taken out meanwhile
  /// on another phone or the web.
  void reread() => changes.value++;
}
