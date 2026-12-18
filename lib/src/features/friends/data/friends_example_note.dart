import '../../../core/contract/api.g.dart'
    show
        Drink,
        DrinkCategory,
        Friend,
        FriendNote,
        NoteAppearance,
        NoteAroma,
        NoteFact,
        NoteLevel,
        NoteOrigin,
        NoteReaction,
        NoteReactionKind,
        NoteServing,
        ShareCard,
        ShareCardLevel,
        ShareCardRow,
        TasteFitBadge;

/// The note shown to a member with no friend yet, to say what the friends'
/// feed will look like. A made-up friend and a real bottle (탈리스커 10년); what
/// the friend felt agrees with the bottle and with itself: a peated, peppery
/// malt, smoke and pepper on the nose, four and a half stars for a "yes,
/// again". It is made as the server makes a note, so the card draws it as it
/// draws a real one. The bottle's photo is bundled in the app (an `asset:` address), so the
/// example shows it without a download.
final FriendNote friendsExampleNote = FriendNote(
  id: 'example-note',
  friend: const Friend(id: 'example-friend', name: '도윤'),
  recordedAt: DateTime(2026, 12, 1),
  drink: const Drink(
    id: 'example-drink',
    name: '탈리스커 10년',
    nameEn: 'Talisker 10 Year Old',
    category: DrinkCategory.whisky,
    categoryKey: 'whisky',
    styleKey: 'single_malt_whisky',
    styleLabel: '싱글 몰트 위스키',
    abv: 45.8,
    countryCode: 'GB',
    region: '스카이',
    photoUrl: 'asset:assets/images/friends/example_talisker_10.webp',
  ),
  note:
      '스모키한 향에 짭짤한 끝맛, 톡 쏘는 후추 맛까지 개성이 확실하다. 니트로 첫 모금 넘길 땐 도수감이 살짝 치고 올라오긴 하는데, 훈제 연어 한 점 곁들이니까 기름기랑 훈연향이 기가 막히게 붙어서 병째로 순삭함.',
  revisit: 'want_again',
  revisitLabel: '꼭 다시 마시고 싶어요',
  badge: TasteFitBadge.star,
  rating: 4.5,
  pairing: '훈제 연어',
  reactions: const <NoteReaction>[
    NoteReaction(kind: NoteReactionKind.cheers, count: 3, mine: false),
    NoteReaction(kind: NoteReactionKind.yummy, count: 5, mine: true),
    NoteReaction(kind: NoteReactionKind.tried, count: 2, mine: false),
    NoteReaction(kind: NoteReactionKind.drinkTogether, count: 1, mine: false),
  ],
  levels: const <NoteLevel>[
    NoteLevel(
      key: 'axis:sweetness',
      label: '단맛',
      value: '라이트 스위트',
      level: 2,
      ends: <String>['드라이', '스위트'],
    ),
    NoteLevel(
      key: 'axis:body',
      label: '바디',
      value: '미디엄',
      level: 3,
      ends: <String>['라이트', '헤비'],
    ),
    NoteLevel(
      key: 'axis:spice',
      label: '자극',
      value: '스파이시',
      level: 4,
      ends: <String>['마일드', '강렬함'],
    ),
    NoteLevel(
      key: 'axis:peat',
      label: '피트',
      value: '미디엄 피트',
      level: 3,
      ends: <String>['논피트', '강한 피트'],
    ),
    NoteLevel(
      key: 'axis:finish_length',
      label: '여운',
      value: '롱',
      level: 4,
      ends: <String>['쇼트', '롱 피니시'],
    ),
    NoteLevel(
      key: 'axis:finish_character',
      label: '끝맛',
      value: '알싸한 스파이스',
      level: 4,
      ends: <String>['깔끔함', '스모키'],
    ),
  ],
  aromas: const <NoteAroma>[
    NoteAroma(key: 'aroma:smoke', label: '스모키'),
    NoteAroma(key: 'aroma:peat', label: '피트'),
    NoteAroma(key: 'aroma:saline', label: '바닷바람'),
    NoteAroma(key: 'aroma:pepper', label: '후추'),
  ],
  appearance: const NoteAppearance(
    color: '밝은 금빛',
    colorKey: 'gold',
    colorSwatch: '#D8B35B',
    texture: '매끄럽고 적당함',
    textureKey: 'medium',
    textureIcon: 'legs_medium',
  ),
  serving: const <NoteServing>[NoteServing(key: 'neat', label: '니트')],
  origin: const NoteOrigin(label: '증류소', value: '탈리스커'),
  place: '영국 스카이섬',
  placeShort: '영국 스카이섬',
  facts: const <NoteFact>[
    NoteFact(label: '산지', value: '영국 스카이'),
    NoteFact(label: '제조·숙성', value: '아메리칸 오크'),
    NoteFact(label: '제조·숙성', value: '피트 처리 맥아'),
    NoteFact(label: '숙성 연수', value: '10년'),
  ],
);

/// What the example's friend line says instead of the recorded day: the
/// example reads as a friend's news from last night.
const friendsExampleDay = '어젯밤';

/// The reaction the example points at, as a friend gave it.
const friendsExampleHint = (
  kind: NoteReactionKind.drinkTogether,
  text: '민수님이 \'같이 마시자\'를 눌렀어요',
);

/// The recommendation card of the same bottle, as the server makes one from
/// that note: its aromas, the whisky's three taste levels from what was felt,
/// the catalog's price band and cask, and a short line as the words.
const ShareCard friendsExampleShareCard = ShareCard(
  drinkId: 'example-drink',
  name: '탈리스커 10년',
  line: '싱글 몰트 위스키 · 45.8%',
  place: '영국 스카이섬',
  quote: '갈 땐 가더라도 싱글몰트 한 잔쯤은 괜찮잖아?',
  details: <ShareCardRow>[
    ShareCardRow(label: '향', text: '스모키 · 피트 · 바닷바람'),
    ShareCardRow(
      label: '맛',
      levels: <ShareCardLevel>[
        ShareCardLevel(label: '단맛', level: 2),
        ShareCardLevel(label: '바디', level: 3),
        ShareCardLevel(label: '피트', level: 3),
      ],
    ),
    ShareCardRow(label: '가격대', text: '5~10만원'),
    ShareCardRow(label: '숙성', text: '아메리칸 오크'),
  ],
  tone: '#7a4a1c',
  tones: <String>['#7a4a1c'],
);

/// The bundled photo of the example bottle.
const friendsExamplePhoto = 'assets/images/friends/example_talisker_10.webp';
