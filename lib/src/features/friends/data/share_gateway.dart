import '../../../core/contract/api.g.dart' show FavoriteDrink, ShareCard;

export '../../../core/contract/api.g.dart'
    show FavoriteDrink, ShareCard, ShareCardLevel, ShareCardRow;

/// The share card of a record, the link it is sent with, and the member's
/// 간직한 노트, as the app asks the server for them. A failure is a
/// `FriendsGatewayException`.
abstract interface class ShareGateway {
  /// What the card of the member's record [recordId], or of a drink they
  /// have not recorded ([drinkId]), says; the server decides every word and
  /// the colour. One of the two is given.
  Future<ShareCard> card({String? recordId, String? drinkId});

  /// The link a card is sent with: the public page of a bottle share link
  /// made now, carrying the sender's [message] and the [tone] they picked.
  /// One of [recordId] and [drinkId] is given.
  Future<String> link({
    String? recordId,
    String? drinkId,
    String? message,
    String? tone,
  });

  /// The member's 간직한 노트, newest first.
  Future<List<FavoriteDrink>> favorites();

  /// Puts the member's record [recordId] among their 간직한 노트 or takes it
  /// out.
  Future<void> setFavorite(String recordId, {required bool favorite});
}
