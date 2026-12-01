import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_search_gateway.dart';
import 'package:soolgyul/src/features/taste_fit/data/catalog_search_session.dart';
import 'package:soolgyul/src/features/taste_fit/data/label_layout.dart';
import 'package:soolgyul/src/features/taste_fit/data/label_photo_finder.dart';
import 'package:soolgyul/src/features/taste_fit/data/label_text_recognizer.dart';

import '../support/fake_search.dart';

const _doubleWood = CatalogDrink(
  id: 'balvenie-12',
  displayName: '발베니 12년 더블우드',
  nameEn: 'The Balvenie 12 DoubleWood',
  category: DrinkCategory.whisky,
);

const _doubleWood17 = CatalogDrink(
  id: 'balvenie-17',
  displayName: '발베니 17년 더블우드',
  nameEn: 'The Balvenie 17 DoubleWood',
  category: DrinkCategory.whisky,
);

/// The front of a Balvenie bottle as a phone reads it, its age unread.
const _balvenieLabel = <String>['THE BALVENIE', 'DoubleWood'];

BottleBox _placed(double left, double top, double bottom) =>
    BottleBox(left: left, top: top, right: left + 0.2, bottom: bottom);

/// A server that finds both DoubleWoods for every label, unsure which; with
/// the bottle's photo its check names [answer] (a drink's id, `null` for
/// none), or the call fails when [answer] throws.
class _Server extends FakeCatalog {
  _Server(this.answer)
    : super(const <CatalogDrink>[_doubleWood, _doubleWood17]);

  final String? Function() answer;
  final List<({List<String> lines, bool cut, int? photoBytes})> asked =
      <({List<String> lines, bool cut, int? photoBytes})>[];

  @override
  Future<LabelDrinks> findLabelDrinks(
    List<LabelLine> lines, {
    required bool cut,
    Uint8List? photo,
  }) async {
    asked.add((
      lines: <String>[for (final line in lines) line.text],
      cut: cut,
      photoBytes: photo?.length,
    ));
    final queries = <String>[for (final line in lines) line.text];
    if (photo == null) {
      return LabelDrinks(
        state: LabelFindState.unsure,
        drinks: results,
        queries: queries,
      );
    }
    final id = answer();
    final named = results.where((drink) => drink.id == id).toList();
    return LabelDrinks(
      state: named.isEmpty ? LabelFindState.none : LabelFindState.sure,
      drinks: named,
      queries: queries,
    );
  }
}

Future<LabelDrinks> _find(
  CatalogSearchGateway catalog,
  LabelTextRecognizer recognizer, {
  bool checksAsFound = true,
}) => LabelPhotoFinder(
  catalog,
  checksAsFound: checksAsFound,
).readAndFind(recognizer, labelPhotoPath, current: () => true, onRead: (_) {});

void main() {
  test('of several bottles the one nearest the middle is tried first', () {
    final edge = _placed(0.0, 0.1, 0.9);
    final middle = _placed(0.4, 0.1, 0.9);
    expect(nearestMiddle(<BottleBox>[edge, middle]), <BottleBox>[middle, edge]);
  });

  test('of a photo of several only the bottle nearest the middle that shows '
      'text is read, and sent as a cut-out', () async {
    final far = bottleCut(0.0, const <String>['아드벡', '10년']);
    final blank = (
      box: const BottleBox(left: 0.35, top: 0.1, right: 0.65, bottom: 0.9),
      lines: const <ReadLine>[],
    );
    final next = bottleCut(0.55, _balvenieLabel);
    final recognizer = FakeBottleReader(<BottleCut>[far, blank, next]);
    final server = _Server(() => _doubleWood.id);

    final found = await _find(server, recognizer);

    expect(recognizer.read, <BottleBox>[blank.box, next.box]);
    expect(recognizer.wholeReads, 0);
    expect(recognizer.photographed, <BottleBox?>[next.box]);
    expect(server.asked.single.lines, _balvenieLabel);
    expect(server.asked.single.cut, isTrue);
    expect(found.drinks, <CatalogDrink>[_doubleWood]);
  });

  test(
    'a photo read whole goes with the bottle the phone picks out of it',
    () async {
      final recognizer = FakeBottleReader(const <BottleCut>[]);
      final server = _Server(() => _doubleWood17.id);

      final found = await _find(server, recognizer);

      expect(recognizer.photographed, <BottleBox?>[null]);
      expect(server.asked.single.cut, isFalse);
      expect(server.asked.single.photoBytes, 2);
      expect(found.sure, isTrue);
      expect(found.drinks, <CatalogDrink>[_doubleWood17]);
    },
  );

  test(
    'a phone that cannot make the bottle\'s photo asks without it',
    () async {
      final server = _Server(() => _doubleWood17.id);

      final found = await _find(
        server,
        FakeBottleReader(const <BottleCut>[], jpeg: null),
      );

      expect(server.asked.single.photoBytes, isNull);
      expect(found.drinks, hasLength(2));
    },
  );

  test('a photo that read nothing asks the server nothing', () async {
    final server = _Server(() => null);
    final found = await _find(server, FakeBottleReader(null, wholeTexts: []));

    expect(server.asked, isEmpty);
    expect(found.state, LabelFindState.none);
    expect(found.queries, isEmpty);
  });

  group('a photo checked only when its drinks are asked for', () {
    test(
      'is asked without its photo first, and with it when checked',
      () async {
        final server = _Server(() => _doubleWood.id);
        final finder = LabelPhotoFinder(server, checksAsFound: false);
        late LabelPhotoRead kept;
        final found = await finder.readAndFind(
          FakeBottleReader(const <BottleCut>[]),
          labelPhotoPath,
          current: () => true,
          onRead: (read) => kept = read,
        );
        expect(server.asked.single.photoBytes, isNull);
        expect(found.drinks, hasLength(2));

        final checked = await finder.checked(found, kept);
        expect(server.asked.last.photoBytes, 2);
        expect(checked.drinks, <CatalogDrink>[_doubleWood]);
      },
    );

    test('a check that fails leaves the first answer, and a label that '
        'found nothing is not checked', () async {
      final server = _Server(() => throw const CatalogSearchException());
      final finder = LabelPhotoFinder(server, checksAsFound: false);
      late LabelPhotoRead kept;
      final found = await finder.readAndFind(
        FakeBottleReader(const <BottleCut>[]),
        labelPhotoPath,
        current: () => true,
        onRead: (read) => kept = read,
      );

      expect(await finder.checked(found, kept), same(found));
      final asked = server.asked.length;
      await finder.checked(LabelDrinks.nothing, kept);
      expect(server.asked, hasLength(asked));
    });
  });

  test('a session shows the checked drink alone, and a miss as a label '
      'nobody matches', () async {
    String? answer = _doubleWood17.id;
    final server = _Server(() => answer);
    final events = FakeDiscoveryEvents();
    final session = CatalogSearchSession(() => server, events: () => events);
    addTearDown(session.dispose);
    final recognizer = FakeBottleReader(const <BottleCut>[]);

    await session.scanLabel(recognizer, XFile(labelPhotoPath));
    expect(session.matches, <CatalogDrink>[_doubleWood17]);
    expect(events.events.last, startsWith('label_match '));

    answer = null;
    await session.scanLabel(recognizer, XFile(labelPhotoPath));
    expect(session.matches, isEmpty);
    expect(session.labelQueries, isNotEmpty);
    expect(events.events.last, startsWith('label_miss '));

    // A search repeated after a failure sends the same read again.
    await session.retry();
    expect(server.asked, hasLength(3));
    expect(recognizer.photographed, hasLength(2));
  });
}
