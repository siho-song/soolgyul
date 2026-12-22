import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../../core/contract/api.g.dart';
import '../../../core/errors/error_report.dart';
import '../../catalog/data/catalog_drink.dart';
import 'fit_judgments.dart';
import 'saved_drinks_gateway.dart';

/// 내 술 저장고 and 최근 스캔한 술 through the contract: every drink comes as
/// the contract's Drink, and what a judgment's list holds, in what order
/// and with what verdicts, and the verdict kept with a saved drink are the
/// server's.
class ContractSavedDrinksGateway implements SavedDrinksGateway, FitJudgments {
  const ContractSavedDrinksGateway(this._api);
  final SoolgyulApi _api;

  @override
  Future<bool> isSaved(String drinkId) => _api.isMyDrinkSaved(drinkId: drinkId);

  @override
  Future<void> save(String drinkId) => _api.saveMyDrink(drinkId: drinkId);

  @override
  Future<void> unsave(String drinkId) => _api.unsaveMyDrink(drinkId: drinkId);

  @override
  Future<FitJudgmentsPage> judgments({
    FitJudgmentSource? source,
    int offset = 0,
    int limit = 20,
  }) async {
    final page = await _api.getMyFitJudgments(
      source: source,
      offset: offset,
      limit: limit,
    );
    return FitJudgmentsPage(
      total: page.total,
      judgments: [
        for (final judgment in page.judgments)
          FitJudgment(
            id: judgment.id,
            source: judgment.source,
            judgedAt: judgment.judgedAt.toLocal(),
            drinks: [
              for (final drink in judgment.drinks) CatalogDrink.of(drink, _api),
            ],
          ),
      ],
    );
  }

  /// How long a label may take: the server gives its model's check of the
  /// bottle's photo twelve seconds, after a search of a second or two.
  static const Duration _labelWait = Duration(seconds: 30);

  /// How long a photo of a list may take: a cart answers in three to five
  /// seconds, a long menu in up to fifteen.
  static const Duration _photoWait = Duration(seconds: 30);

  @override
  Future<FitListView> addLabel(
    String judgmentId,
    List<LabelLine> lines, {
    required bool cut,
    Uint8List? photo,
    PhotoVector? photoVector,
    ScanPhoto? scanPhoto,
  }) async {
    Future<FitListView> ask(ScanPhoto? scanPhoto) => _list(
      _api
          .addLabelToFitList(
            judgmentId: judgmentId,
            lines: lines
                .take(SoolgyulApi.addLabelToFitListLinesMaxItems)
                .toList(growable: false),
            cut: cut,
            photo: photo == null ? null : base64Encode(photo),
            photoVector: photoVector,
            scanPhoto: scanPhoto,
          )
          .timeout(_labelWait),
    );

    if (scanPhoto == null) return ask(null);
    try {
      return await ask(scanPhoto);
    } on FitListException catch (failure) {
      if (failure.code != _tooLarge) rethrow;
      return ask(null);
    }
  }

  /// What a server older than the bottle reading refuses an album photo
  /// with: it takes a smaller request than one that carries a photo.
  static const String _tooLarge = 'json_body_too_large';

  @override
  Future<FitListView> addPhoto(
    String judgmentId,
    PhotoList kind,
    List<PhotoLine> lines, {
    BottleOfPhoto? bottle,
    ScanPhoto? scanPhoto,
  }) async {
    Future<FitListView> ask(BottleOfPhoto? bottle, [ScanPhoto? scanPhoto]) =>
        _list(
          _api
              .addPhotoToFitList(
                judgmentId: judgmentId,
                kind: kind,
                lines: <PhotoLine>[
                  for (final line in lines.take(
                    SoolgyulApi.addPhotoToFitListLinesMaxItems,
                  ))
                    PhotoLine(
                      text: line.text.length > PhotoLine.textMaxLength
                          ? line.text.substring(0, PhotoLine.textMaxLength)
                          : line.text,
                      left: line.left.clamp(
                        PhotoLine.leftMin,
                        PhotoLine.leftMax,
                      ),
                      top: line.top.clamp(PhotoLine.topMin, PhotoLine.topMax),
                    ),
                ],
                scanPhoto: scanPhoto,
                bottle: bottle == null
                    ? null
                    : BottleRead(
                        lines: bottle.lines
                            .take(BottleRead.linesMaxItems)
                            .toList(growable: false),
                        cut: bottle.cut,
                        photo: switch (bottle.photo) {
                          final photo? => base64Encode(photo),
                          null => null,
                        },
                        photoVector: bottle.photoVector,
                      ),
                // This app lets the member tell the bottle of a name several
                // go by.
                chooseBottles: true,
              )
              .timeout(_photoWait),
        );
    if (scanPhoto != null) {
      try {
        return await ask(bottle, scanPhoto);
      } on FitListException catch (failure) {
        if (failure.code != _tooLarge) rethrow;
      }
    }
    if (bottle == null) return ask(null);
    try {
      return await ask(bottle);
    } on FitListException catch (failure) {
      if (failure.code != _tooLarge) rethrow;
      // Asked as a list alone, which is all that server reads.
      return ask(null);
    }
  }

  @override
  Future<FitListView> addDrink(
    String judgmentId,
    FitJudgmentSource source,
    String drinkId, {
    String? name,
  }) => _list(
    _api.addDrinkToFitList(
      judgmentId: judgmentId,
      source: source,
      drinkId: drinkId,
      name: name,
    ),
  );

  @override
  Future<FitListView> list(String judgmentId) =>
      _list(_api.getMyFitList(judgmentId: judgmentId));

  /// [asked]'s list as the app shows it. A refusal, a slow answer or a
  /// phone without a network is ordinary; anything else is reported.
  Future<FitListView> _list(Future<FitList> asked) async {
    try {
      return FitListView.of(
        await asked,
        (drink) => CatalogDrink.of(drink, _api),
      );
    } on ApiFailure catch (failure) {
      throw FitListException(code: failure.code);
    } on TimeoutException catch (error) {
      throw FitListException(cause: error);
    } catch (error, stack) {
      reportError(error, stack, where: 'fit list');
      throw FitListException(cause: error);
    }
  }

  @override
  Future<void> deleteJudgments(List<String> judgmentIds) =>
      _api.deleteMyFitJudgments(judgmentIds: judgmentIds);

  @override
  Future<void> clearJudgments() => _api.clearMyFitJudgments();
}
