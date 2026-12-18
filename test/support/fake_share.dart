import 'package:soolgyul/src/features/friends/data/friends_gateway.dart'
    show FriendsGatewayException;
import 'package:soolgyul/src/features/friends/data/share_gateway.dart';
import 'package:soolgyul/src/features/friends/presentation/share_card/share_card_sender.dart';

import 'fake_social.dart';

/// A share card as the server writes it; [rating] and [revisit] decide
/// whether the sheet after saving is offered.
ShareCard testShareCard(
  String recordId, {
  num? rating = 4.5,
  String? revisit,
  String name = '라프로익 10년',
  String line = '싱글 몰트 위스키 · 40%',
  String? place = '영국 아일라',
  String? quote = '연기가 부드러웠어요',
  List<ShareCardRow> details = const <ShareCardRow>[
    ShareCardRow(label: '향', text: '스모키 · 바닷바람 · 바닐라'),
    ShareCardRow(
      label: '맛',
      levels: <ShareCardLevel>[
        ShareCardLevel(label: '단맛', level: 2),
        ShareCardLevel(label: '바디', level: 4),
        ShareCardLevel(label: '피트', level: 3),
      ],
    ),
    ShareCardRow(label: '가격대', text: '5~10만원'),
    ShareCardRow(label: '숙성', text: '버번 캐스크'),
  ],
  String? photoUrl,
  String? draft,
  bool drinkOnly = false,
  String tone = '#7A4B3A',
  List<String> tones = const <String>['#7A4B3A', '#6B1D2E', '#4A5A70'],
}) => ShareCard(
  recordId: drinkOnly ? null : recordId,
  drinkId: 'drink-$recordId',
  name: name,
  photoUrl: photoUrl,
  line: line,
  place: place,
  quote: quote,
  details: details,
  tone: tone,
  tones: tones,
  rating: rating,
  revisit: revisit,
  draft: draft,
);

/// A favourite as the server lists it: record `rec-<n>` of drink `drink-<n>`.
FavoriteDrink testFavorite(
  int n, {
  String? name,
  num? rating = 4,
  String? memo,
}) => FavoriteDrink(
  drink: testContractDrink('drink-$n', name ?? '술 $n'),
  recordId: 'rec-$n',
  rating: rating,
  memo: memo,
  recordedAt: DateTime.utc(2026, 11, 1, n),
  addedAt: DateTime.utc(2026, 12, 1, n),
);

/// The share gateway, answering from memory.
class FakeShare implements ShareGateway {
  /// The cards by record id; a record without one fails to read.
  final cards = <String, ShareCard>{};

  /// The member's 간직한 노트, newest first.
  List<FavoriteDrink> favs = <FavoriteDrink>[];

  /// What a favourite change throws; null lets it through.
  FriendsGatewayException? favoriteFailure;

  final done = <String>[];

  @override
  Future<ShareCard> card({String? recordId, String? drinkId}) async {
    final key = recordId ?? drinkId!;
    done.add('card:$key');
    return cards[key] ?? (throw const FriendsGatewayException());
  }

  /// What each link was made with: `link:<id>` and the words and tone.
  final links = <({String id, String? message, String? tone})>[];

  @override
  Future<String> link({
    String? recordId,
    String? drinkId,
    String? message,
    String? tone,
  }) async {
    final key = recordId ?? drinkId!;
    done.add('link:$key');
    links.add((id: key, message: message, tone: tone));
    return 'https://soolgyul.test/share/#s=token-$key';
  }

  @override
  Future<List<FavoriteDrink>> favorites() async => favs;

  @override
  Future<void> setFavorite(String recordId, {required bool favorite}) async {
    done.add('favorite:$recordId:$favorite');
    final failure = favoriteFailure;
    if (failure != null) throw failure;
    if (favorite) {
      final n = recordId.split('-').last;
      favs = <FavoriteDrink>[
        if (!favs.any((each) => each.recordId == recordId))
          testFavorite(int.tryParse(n) ?? 0),
        ...favs,
      ];
    } else {
      favs = <FavoriteDrink>[
        for (final each in favs)
          if (each.recordId != recordId) each,
      ];
    }
  }
}

/// A sender that keeps what it was asked to send.
class FakeShareCardSender implements ShareCardSender {
  final sent = <({ShareCard card, String link})>[];

  /// Whether a send is reported as sent.
  bool result = true;

  @override
  Future<bool> send({required ShareCard card, required String link}) async {
    sent.add((card: card, link: link));
    return result;
  }
}
