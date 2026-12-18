import '../../../core/contract/api.g.dart';
import 'friends_gateway.dart' show FriendsGatewayException;
import 'invite_link.dart';
import 'share_gateway.dart';

/// The share card and 간직한 노트 through the contract.
class ContractShareGateway implements ShareGateway {
  const ContractShareGateway(this._api, {required this.linkBaseUrl});

  final SoolgyulApi _api;

  /// The intro site the share link points to.
  final String linkBaseUrl;

  @override
  Future<ShareCard> card({String? recordId, String? drinkId}) =>
      _asked(() async {
        final card = await _api.getShareCard(
          recordId: recordId,
          drinkId: drinkId,
        );
        return ShareCard(
          recordId: card.recordId,
          drinkId: card.drinkId,
          name: card.name,
          photoUrl: _api.url(card.photoUrl),
          line: card.line,
          place: card.place,
          draft: card.draft,
          quote: card.quote,
          details: card.details,
          tone: card.tone,
          tones: card.tones,
          rating: card.rating,
          revisit: card.revisit,
        );
      });

  @override
  Future<String> link({
    String? recordId,
    String? drinkId,
    String? message,
    String? tone,
  }) => _asked(() async {
    final made = await _api.createBottleShare(
      recordId: recordId,
      drinkId: drinkId,
      message: message,
      tone: tone,
    );
    return InviteLinks.share.build(linkBaseUrl, made.token).toString();
  });

  @override
  Future<List<FavoriteDrink>> favorites() =>
      _asked(() async => (await _api.getMyFavoriteDrinks()).drinks);

  @override
  Future<void> setFavorite(String recordId, {required bool favorite}) => _asked(
    () => _api.setFavoriteRecord(recordId: recordId, favorite: favorite),
  );

  static Future<T> _asked<T>(Future<T> Function() ask) async {
    try {
      return await ask();
    } on ApiFailure catch (failure) {
      throw FriendsGatewayException(code: failure.code);
    } catch (error) {
      throw FriendsGatewayException(cause: error);
    }
  }
}
