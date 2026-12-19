import 'dart:typed_data';

import 'package:soolgyul/src/core/contract/api.g.dart';
import 'package:soolgyul/src/features/catalog/data/catalog_drink.dart';
import 'package:soolgyul/src/features/friends/data/friends_gateway.dart';

CatalogDrink testBottle(int n, [String? name]) => CatalogDrink(
  id: 'bottle-$n',
  displayName: name ?? '술 $n',
  category: DrinkCategory.whisky,
  styleLabel: '싱글 몰트',
);

Drink testContractDrink(
  String id,
  String name, {
  String? photoUrl,
  num? abv,
  String? region,
  String? nameEn,
  String categoryKey = 'whisky',
}) => Drink(
  id: id,
  name: name,
  nameEn: nameEn,
  category: DrinkCategory.whisky,
  categoryKey: categoryKey,
  styleKey: null,
  styleLabel: '싱글 몰트',
  abv: abv,
  countryCode: null,
  region: region,
  photoUrl: photoUrl,
);

/// A friend's shown note; the newest has the largest [n].
FriendNote testFriendNote(
  int n, {
  Friend friend = const Friend(id: 'f1', name: '도윤'),
  String? note = '연기가 부드러웠어요',
  String? revisit = 'want_again',
  TasteFitBadge badge = TasteFitBadge.star,
  num? rating,
  String? pairing,
  String? fitLine,
  List<NoteLevel>? levels,
  List<NoteAroma>? aromas,
  NoteAppearance? appearance,
  List<NoteServing>? serving,
  String? vintage,
  List<NoteFact>? facts,
  NoteOrigin? origin,
  String? place,
  String? placeShort,
  NoteSheet? sheet,
  DateTime? recordedAt,
  Drink? drink,
  String? revisitLabel,
  List<NoteReaction>? reactions,
  String? cardId,
}) => FriendNote(
  id: 'note-$n',
  cardId: cardId,
  friend: friend,
  recordedAt: recordedAt ?? DateTime.utc(2026, 12, 1).add(Duration(days: n)),
  drink: drink ?? testContractDrink('drink-$n', '라프로익 $n년'),
  note: note,
  revisit: revisit,
  revisitLabel: revisitLabel,
  reactions: reactions,
  badge: badge,
  rating: rating,
  pairing: pairing,
  fitLine: fitLine,
  levels: levels,
  aromas: aromas,
  appearance: appearance,
  serving: serving,
  vintage: vintage,
  facts: facts,
  origin: origin,
  place: place,
  placeShort: placeShort,
  sheet: sheet,
);

/// What the tasting note sheet draws of a friend's note, as the server makes
/// it: the card's own note and what the friend wrote, never what is private
/// (the price, the shop, the day bought, the company are null).
NoteSheet testNoteSheet({
  String memo = '연기가 부드러웠어요',
  String? originalName,
  num? rating = 4.5,
  String? pairing = '훈제 치즈',
  List<String> serving = const <String>['neat'],
  int? vintageYear,
  String? appearance = 'amber',
  String? texture = 'legs_medium',
  List<Map<String, Object?>> facts = const <Map<String, Object?>>[
    <String, Object?>{'label': '생산자', 'value': '라프로익 증류소'},
    <String, Object?>{'label': '산지', 'value': '아일라'},
    <String, Object?>{'label': '숙성', 'value': '셰리 캐스크'},
  ],
  List<NoteAroma> palate = const <NoteAroma>[
    NoteAroma(
      key: 'aroma:cherry',
      label: '체리',
      help: TasteCardTerm(
        key: 'aroma:cherry',
        word: '체리',
        label: '체리',
        kind: '향',
        description: '잘 익은 체리 같은 달콤한 향이에요.',
      ),
    ),
    NoteAroma(key: 'aroma:vanilla', label: '바닐라'),
  ],
  List<NoteAroma> finish = const <NoteAroma>[
    NoteAroma(key: 'aroma:pepper', label: '후추'),
  ],
}) => NoteSheet.fromJson(<String, Object?>{
  'note': <String, Object?>{
    'original_name': originalName,
    'facts': facts,
    'nose': <Object?>[
      <String, Object?>{
        'label': '마음에 들었어요',
        'marks': <Object?>[
          <String, Object?>{
            'label': '스모키',
            'felt': 'liked',
            'aroma_key': 'smoke',
          },
        ],
      },
    ],
    'balance': <Object?>[
      <String, Object?>{
        'key': 'sweetness',
        'label': '단맛',
        'mark': null,
        'word': null,
        'felt': null,
        'said': '조금 달아요',
        'level': 2,
      },
      <String, Object?>{
        'key': 'body',
        'label': '바디',
        'mark': null,
        'word': null,
        'felt': null,
        'said': '묵직해요',
        'level': 4,
      },
    ],
    'texture': <Object?>[],
    'finish_balance': <Object?>[
      <String, Object?>{
        'key': 'finish_length',
        'label': '여운',
        'mark': null,
        'word': null,
        'felt': null,
        'said': '길어요',
        'level': 4,
      },
    ],
    'revisit': '꼭 다시 마시고 싶어요',
    'appearance': <String, Object?>{
      'label': '외관',
      'groups': <Object?>[
        <String, Object?>{
          'key': 'appearance',
          'label': '색상',
          'prompt': '색상을 선택해 주세요',
          'options': <Object?>[
            <String, Object?>{
              'key': 'amber',
              'label': '호박색',
              'swatch': '#C98B2B',
            },
          ],
        },
        <String, Object?>{
          'key': 'appearance_texture',
          'label': '점성',
          'prompt': '점성을 선택해 주세요',
          'options': <Object?>[
            <String, Object?>{
              'key': 'legs_medium',
              'label': '부드러움',
              'icon': 'legs_medium',
            },
          ],
        },
      ],
    },
    'serving': <String, Object?>{
      'label': '음용 방식',
      'prompt': '어떻게 마셨나요',
      'options': <Object?>[
        <String, Object?>{'key': 'neat', 'label': '니트', 'short': '니트'},
        <String, Object?>{'key': 'rocks', 'label': '온더락'},
      ],
    },
  },
  'entries': <String, Object?>{
    'appearance': appearance,
    'appearance_texture': texture,
    'serving': serving,
    'pairing': pairing,
    'companion_place': null,
    'rating': rating,
    'purchased_on': null,
    'price_won': null,
    'purchase_place': null,
    'memo': memo,
    'vintage_year': vintageYear,
    'palate_aromas': <Object?>[for (final a in palate) a.key.split(':').last],
    'finish_aromas': <Object?>[for (final a in finish) a.key.split(':').last],
  },
  'palate_aromas': <Object?>[for (final a in palate) a.toJson()],
  'finish_aromas': <Object?>[for (final a in finish) a.toJson()],
});

/// A friends gateway that answers from memory and keeps what it was asked.
class FakeFriends implements FriendsGateway {
  FakeFriends([List<Friend>? friends])
    : list = friends ?? <Friend>[const Friend(id: 'f1', name: '도윤')];

  List<Friend> list;
  final done = <String>[];

  /// What taking a bottle share link answers.
  FriendAccept acceptingShare = (
    status: FriendAcceptStatus.friends,
    friend: const Friend(id: 'f2', name: '하린'),
    share: BottleShare(
      open: true,
      sender: const BottleShareSender(name: '하린'),
      drink: testContractDrink('drink-share', '라프로익 10년'),
      message: '이거 마셔 봐',
      note: '연기가 부드러웠어요',
      revisit: 'want_again',
      sheet: testNoteSheet(),
    ),
  );

  @override
  Future<BottleShareLink> createShare({
    String? drinkId,
    String? recordId,
    String? message,
  }) async {
    done.add('share:$drinkId:$recordId:$message');
    return const BottleShareLink(token: 'sharetoken0123456');
  }

  /// What reading a share link answers.
  BottleShare? reading;

  @override
  Future<BottleShare> share(String token) async {
    done.add('share:$token');
    return reading ?? acceptingShare.share ?? const BottleShare(open: false);
  }

  @override
  Future<FriendAccept> acceptShare(String token) async {
    done.add('acceptShare:$token');
    return acceptingShare;
  }

  /// The friends' shown notes, the newest first; a page is [pageSize].
  List<FriendNote> notes = <FriendNote>[];
  int pageSize = 20;

  /// What a feed read throws; null lets it through.
  FriendsGatewayException? feedFailure;

  /// Fails only the pages after the first (a read with `before`).
  FriendsGatewayException? morePageFailure;

  /// The member's own friend-visible notes (내 피드), the newest first.
  List<FriendNote> myNotes = <FriendNote>[];

  /// What a call that must fail throws; null lets it through.

  final records = <String, bool>{};

  @override
  Future<List<Friend>> friends() async => list;

  /// The member's own photo url; null without one.
  String? photo;
  final uploaded = <Uint8List>[];

  @override
  Future<String?> myPhoto() async => photo;

  @override
  Future<String?> setPhoto(Uint8List bytes) async {
    uploaded.add(bytes);
    return photo = 'https://photos.test/me.jpg';
  }

  @override
  Future<void> removePhoto() async {
    done.add('removePhoto');
    photo = null;
  }

  /// The members a nickname finds, by the nickname in lower case.
  final people = <String, FriendSearchPerson>{};

  @override
  Future<FriendSearchPerson?> search(String nickname) async {
    done.add('search:$nickname');
    if (failure case final failure?) throw failure;
    return people[nickname.trim().toLowerCase()];
  }

  /// What a call fails with; null lets it through.
  FriendsGatewayException? failure;

  /// What asking a member to be friends answers.
  String requesting = 'requested';

  @override
  Future<String> request(String userId) async {
    done.add('request:$userId');
    if (failure case final failure?) throw failure;
    return requesting;
  }

  /// The requests others made to the member.
  List<FriendRequest> incoming = <FriendRequest>[];

  @override
  Future<List<FriendRequest>> requests() async => incoming;

  @override
  Future<FriendAccept> acceptRequest(String userId) async {
    done.add('acceptRequest:$userId');
    final request = incoming.where((each) => each.id == userId).firstOrNull;
    if (request == null) {
      return (status: FriendAcceptStatus.notFound, friend: null, share: null);
    }
    incoming = <FriendRequest>[
      for (final each in incoming)
        if (each.id != userId) each,
    ];
    final friend = Friend(
      id: request.id,
      name: request.name,
      photoUrl: request.photoUrl,
    );
    list = <Friend>[friend, ...list];
    return (status: FriendAcceptStatus.friends, friend: friend, share: null);
  }

  @override
  Future<void> declineRequest(String userId) async {
    done.add('declineRequest:$userId');
    incoming = <FriendRequest>[
      for (final each in incoming)
        if (each.id != userId) each,
    ];
  }

  @override
  Future<void> cancelRequest(String userId) async {
    done.add('cancelRequest:$userId');
  }

  @override
  Future<void> remove(String userId) async {
    done.add('remove:$userId');
    list = <Friend>[
      for (final friend in list)
        if (friend.id != userId) friend,
    ];
  }

  @override
  Future<FriendFeed> feed({
    DateTime? before,
    String? friendId,
    bool mine = false,
  }) async {
    if (feedFailure case final failure?) throw failure;
    if (before != null && morePageFailure != null) throw morePageFailure!;
    final stamp = before?.toUtc().toIso8601String();
    done.add(
      mine
          ? 'feed:mine:$stamp'
          : friendId == null
          ? 'feed:$stamp'
          : 'feed:$friendId:$stamp',
    );
    final older = <FriendNote>[
      for (final note in mine ? myNotes : notes)
        if ((before == null || note.recordedAt.isBefore(before)) &&
            (friendId == null || note.friend.id == friendId))
          note,
    ];
    return FriendFeed(
      notes: older.take(pageSize).toList(),
      hasMore: older.length > pageSize,
    );
  }

  /// A reaction refused, as the server refuses one on the member's own note.
  FriendsGatewayException? reactFailure;

  @override
  Future<List<NoteReaction>> react(
    String recordId,
    NoteReactionKind kind,
  ) async {
    done.add('react:$recordId:${kind.wire}');
    if (reactFailure case final failure?) throw failure;
    final note = notes.firstWhere((note) => note.id == recordId);
    final now = <NoteReaction>[
      for (final each in testReactions(note.reactions))
        if (each.kind == kind)
          NoteReaction(
            kind: kind,
            count: each.count + (each.mine ? -1 : 1),
            mine: !each.mine,
          )
        else
          each,
    ];
    notes = <FriendNote>[
      for (final each in notes)
        if (each.id == recordId)
          FriendNote.fromJson(<String, Object?>{
            ...each.toJson(),
            'reactions': <Object?>[for (final r in now) r.toJson()],
          })
        else
          each,
    ];
    return now;
  }

  /// The notices the member has, the newest first; a page is [noticePageSize].
  List<FriendNotice> noticeList = <FriendNotice>[];
  int noticePageSize = 30;
  int unread = 0;

  @override
  Future<FriendNoticeList> notices({DateTime? before}) async {
    done.add('notices:${before?.toUtc().toIso8601String()}');
    final older = <FriendNotice>[
      for (final notice in noticeList)
        if (before == null || notice.createdAt.isBefore(before)) notice,
    ];
    return FriendNoticeList(
      notices: older.take(noticePageSize).toList(),
      hasMore: older.length > noticePageSize,
      unread: unread,
    );
  }

  @override
  Future<int> unreadNotices() async {
    done.add('unreadNotices');
    return unread;
  }

  @override
  Future<void> readNotices({String? id}) async {
    done.add(id == null ? 'readNotices' : 'readNotice:$id');
    unread = 0;
  }

  /// Whether deleting a notice fails.
  bool failDelete = false;

  @override
  Future<void> deleteNotice(String id) async {
    done.add('deleteNotice:$id');
    if (failDelete) throw const FriendsGatewayException();
    noticeList = <FriendNotice>[
      for (final each in noticeList)
        if (each.id != id) each,
    ];
  }

  @override
  Future<bool> recordPublic(String recordId) async =>
      records[recordId] ?? false;

  @override
  Future<void> setRecordPublic(String recordId, {required bool public}) async {
    done.add('public:$recordId:$public');
    records[recordId] = public;
  }
}

/// One notice of the inbox; the newest has the largest [n].
FriendNotice testNotice(
  int n,
  String kind, {
  Friend actor = const Friend(id: 'f1', name: '도윤'),
  bool read = true,
  String? requestState,
}) => FriendNotice(
  id: 'n$n',
  kind: kind,
  createdAt: DateTime.utc(2026, 12, 1).add(Duration(hours: n)),
  read: read,
  actor: actor,
  requestState: requestState,
);

/// All four reactions with nobody on them, or [from] when it has them.
List<NoteReaction> testReactions([
  List<NoteReaction>? from,
  Map<NoteReactionKind, int> counts = const <NoteReactionKind, int>{},
  Set<NoteReactionKind> mine = const <NoteReactionKind>{},
]) =>
    from ??
    <NoteReaction>[
      for (final kind in NoteReactionKind.known)
        NoteReaction(
          kind: kind,
          count: counts[kind] ?? 0,
          mine: mine.contains(kind),
        ),
    ];
