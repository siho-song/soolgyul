import '../../../core/contract/api.g.dart';
import 'tasting_note_gateway.dart';

/// The 테이스팅 노트 through the contract's getMyTastingNote and
/// saveMyTastingNote: the look, the occasion, the price and the 총평 alike.
class ContractTastingNoteGateway implements TastingNoteGateway {
  ContractTastingNoteGateway(this._api);
  final SoolgyulApi _api;

  @override
  Future<TastingNote> load(String recordId) =>
      _asked(() => _api.getMyTastingNote(recordId: recordId));

  @override
  Future<TastingNote> save(String recordId, TastingNotePatch patch) =>
      _asked(() => _api.saveMyTastingNote(recordId: recordId, note: patch));
}

/// [ask]'s answer. A refusal for want of a member is told as such; any
/// other failure is the caller's to word.
Future<T> _asked<T>(Future<T> Function() ask) async {
  try {
    return await ask();
  } on ApiFailure catch (error) {
    if (error.code == FailureCode.authenticationRequired.wire) {
      throw const TastingNoteException('로그인 후 다시 시도해 주세요.');
    }
    rethrow;
  }
}
