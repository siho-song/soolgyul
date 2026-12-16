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

Drink testContractDrink(String id, String name, {String? photoUrl}) => Drink(
  id: id,
  name: name,
  nameEn: null,
  category: DrinkCategory.whisky,
  categoryKey: 'whisky',
  styleKey: null,
  styleLabel: '싱글 몰트',
  abv: null,
  countryCode: null,
  region: null,
  photoUrl: photoUrl,
);

/// A friend's shown note; the newest has the largest [n].
FriendNote testFriendNote(
  int n, {
  Friend friend = const Friend(id: 'f1', name: '도윤'),
  String? note = '연기가 부드러웠어요',
  String? revisit = 'want_again',
  TasteFitBadge badge = TasteFitBadge.star,
  int curious = 0,
  bool mine = false,
}) => FriendNote(
  id: 'note-$n',
  friend: friend,
  recordedAt: DateTime.utc(2026, 12, 1).add(Duration(days: n)),
  drink: testContractDrink('drink-$n', '라프로익 $n년'),
  note: note,
  revisit: revisit,
  badge: badge,
  curious: FriendNoteCurious(count: curious, mine: mine),
);

/// A friends gateway that answers from memory and keeps what it was asked.
class FakeFriends implements FriendsGateway {
  FakeFriends([List<Friend>? friends])
    : list = friends ?? <Friend>[const Friend(id: 'f1', name: '도윤')];

  List<Friend> list;
  final done = <String>[];
  FriendAccept accepting = (
    status: FriendAcceptStatus.friends,
    friend: const Friend(id: 'f2', name: '하린'),
  );

  /// The friends' shown notes, the newest first; a page is [pageSize].
  List<FriendNote> notes = <FriendNote>[];
  int pageSize = 20;

  /// What a call that must fail throws; null lets it through.
  Object? curiousFailure;

  bool? shareNew;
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

  @override
  Future<FriendInvite> myInvite() async => FriendInvite(
    token: 'friendtokenfriendtokenfriendtoken',
    expiresAt: DateTime.utc(2026, 12, 22),
  );

  /// Whether the invitation a link opens still lasts.
  bool invitationOpen = true;

  @override
  Future<FriendInvitation> invitation(String token) async => invitationOpen
      ? const FriendInvitation(open: true, name: '하린')
      : const FriendInvitation(open: false, name: null);

  @override
  Future<FriendAccept> accept(String token) async {
    done.add('accept:$token');
    return accepting;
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
  Future<FriendFeed> feed({DateTime? before}) async {
    done.add('feed:${before?.toUtc().toIso8601String()}');
    final older = <FriendNote>[
      for (final note in notes)
        if (before == null || note.recordedAt.isBefore(before)) note,
    ];
    return FriendFeed(
      notes: older.take(pageSize).toList(),
      hasMore: older.length > pageSize,
    );
  }

  @override
  Future<FriendNoteCurious> toggleCurious(String recordId) async {
    done.add('curious:$recordId');
    if (curiousFailure case final failure?) throw failure;
    final note = notes.firstWhere((note) => note.id == recordId);
    final curious = FriendNoteCurious(
      count: note.curious.count + (note.curious.mine ? -1 : 1),
      mine: !note.curious.mine,
    );
    notes = <FriendNote>[
      for (final each in notes)
        if (each.id == recordId)
          FriendNote(
            id: each.id,
            friend: each.friend,
            recordedAt: each.recordedAt,
            drink: each.drink,
            note: each.note,
            revisit: each.revisit,
            badge: each.badge,
            curious: curious,
          )
        else
          each,
    ];
    return curious;
  }

  @override
  Future<NoteSharing> sharing({String? recordId}) async => NoteSharing(
    shareNew: shareNew,
    record: recordId == null
        ? null
        : NoteSharingRecord(id: recordId, public: records[recordId] ?? false),
  );

  @override
  Future<NoteSharing> setSharing({
    bool? shareNew,
    String? recordId,
    bool? public,
  }) async {
    done.add('sharing:$shareNew:$recordId:$public');
    if (shareNew != null) this.shareNew = shareNew;
    if (recordId != null && public != null) records[recordId] = public;
    return sharing(recordId: recordId);
  }
}
