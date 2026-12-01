import '../../../core/contract/api.g.dart';
import 'record_note_gateway.dart';
import 'record_price.dart';
import 'tasting_note_gateway.dart';

/// The 테이스팅 노트 through the contract's getMyTastingNote and
/// saveMyTastingNote.
class ContractTastingNoteGateway implements TastingNoteGateway {
  ContractTastingNoteGateway(this._api);
  final SoolgyulApi _api;

  @override
  Future<TastingNote> load(String recordId) => _asked(
    () => _api.getMyTastingNote(recordId: recordId),
    '테이스팅 노트를 불러오지 못했어요. 다시 시도해 주세요.',
  );

  @override
  Future<TastingNote> save(String recordId, TastingNotePatch patch) => _asked(
    () => _api.saveMyTastingNote(recordId: recordId, note: patch),
    '테이스팅 노트를 저장하지 못했어요. 다시 시도해 주세요.',
  );
}

/// The 구매 정보, kept with the record's tasting note.
class ContractRecordPriceGateway implements RecordPriceGateway {
  ContractRecordPriceGateway(this._api);
  final SoolgyulApi _api;

  @override
  Future<RecordPrice?> loadPrice(String recordId) async {
    final note = await _asked(
      () => _api.getMyTastingNote(recordId: recordId),
      '구매 정보를 불러오지 못했어요. 다시 시도해 주세요.',
      RecordPriceException.new,
    );
    return note.priceWon == null && note.purchasePlace == null
        ? null
        : RecordPrice(amount: note.priceWon, place: note.purchasePlace);
  }

  @override
  Future<void> save({required String recordId, int? amount, String? place}) =>
      _asked(
        () => _api.saveMyTastingNote(
          recordId: recordId,
          note: TastingNotePatch(
            priceWon: ToSet(amount),
            purchasePlace: ToSet(place),
          ),
        ),
        '구매 정보를 저장하지 못했어요. 다시 시도해 주세요.',
        RecordPriceException.new,
      );
}

/// The 총평, kept with the record's tasting note.
class ContractRecordNoteGateway implements RecordNoteGateway {
  ContractRecordNoteGateway(this._api);
  final SoolgyulApi _api;

  @override
  Future<String> loadNote(String recordId) async {
    final note = await _asked(
      () => _api.getMyTastingNote(recordId: recordId),
      '총평을 불러오지 못했어요. 다시 시도해 주세요.',
      RecordNoteException.new,
    );
    return note.memo ?? '';
  }

  @override
  Future<void> saveNote({required String recordId, required String note}) =>
      _asked(
        // A blank memo clears it.
        () => _api.saveMyTastingNote(
          recordId: recordId,
          note: TastingNotePatch(memo: ToSet(note)),
        ),
        '총평을 저장하지 못했어요. 다시 시도해 주세요.',
        RecordNoteException.new,
      );
}

/// [ask]'s answer, a refusal worded by [failed] (the sign-in one when the
/// server wants a member).
Future<T> _asked<T>(
  Future<T> Function() ask,
  String failed, [
  Exception Function(String message) wording = TastingNoteException.new,
]) async {
  try {
    return await ask();
  } on ApiFailure catch (error) {
    throw wording(
      error.code == FailureCode.authenticationRequired.wire
          ? '로그인 후 다시 시도해 주세요.'
          : failed,
    );
  }
}
