import 'dart:async';

import 'package:soolgyul/src/features/my_taste/data/my_taste_gateway.dart';

/// Answers [taste], or fails while [failing]; waits for [held] when given.
class FakeMyTasteGateway implements MyTasteGateway {
  FakeMyTasteGateway(this.taste);

  MyTaste taste;
  bool failing = false;
  Completer<void>? held;
  int loads = 0;

  @override
  Future<MyTaste> load() async {
    loads++;
    await held?.future;
    if (failing) throw StateError('no taste');
    return taste;
  }

  @override
  String? photoUrl(String? reference) => reference;
}

TasteRange _range(
  String label,
  String low,
  String high,
  int from,
  int to, [
  List<int> minded = const <int>[],
]) => TasteRange(
  axis: label,
  label: label,
  ends: <String>[low, high],
  liked: TasteBand(from: from, to: to),
  minded: minded,
);

/// A member of six whiskies whose nickname changed twice, one sake, and a
/// wine they would not have again; no Korean drink.
MyTaste myTaste({
  String words = '달콤하고 묵직한',
  String name = '셰리파',
  List<TasteMoment>? moments,
}) => MyTaste(
  openingKind: 'whisky',
  kinds: <KindTaste>[
    KindTaste(
      kind: 'whisky',
      records: 6,
      taste: TasteProfile(
        words: words,
        name: name,
        lookalike: '셰리 캐스크에서 익힌 싱글 몰트',
        lookalikeNote: '건포도와 꿀처럼 달고, 오래 남아요.',
        headline: '꽤 달콤하고, 오래 남는 맛',
        gauges: <TasteRange>[
          _range('단맛', '드라이', '스위트', 3, 5),
          _range('바디', '라이트', '헤비', 3, 4),
          _range('자극', '마일드', '강렬함', 2, 3),
          _range('피트', '논피트', '강한 피트', 1, 2, <int>[5]),
          _range('여운', '쇼트', '롱 피니시', 4, 5),
        ],
        aromas: const <TasteAroma>[
          TasteAroma(key: 'raisin', label: '건포도'),
          TasteAroma(key: 'honey', label: '꿀'),
          TasteAroma(key: 'vanilla', label: '바닐라'),
          TasteAroma(key: 'dark_chocolate', label: '다크 초콜릿'),
          TasteAroma(key: 'oak', label: '오크'),
        ],
        moments:
            moments ??
            <TasteMoment>[
              TasteMoment(
                nickname: '$words $name',
                recordedAt: DateTime(2026, 12, 8),
                note: '글렌드로낙 12년을 드신 날부터',
                changes: const <String>['더 묵직해요', '더 오래 남아요'],
                photoUrl: null,
              ),
              TasteMoment(
                nickname: '순하고 달콤한 버번파',
                recordedAt: DateTime(2026, 11, 2),
                note: '버팔로 트레이스를 드신 날부터',
                changes: const <String>['더 달콤해요'],
                photoUrl: null,
              ),
              TasteMoment(
                nickname: '가볍고 깔끔한 블렌디드파',
                recordedAt: DateTime(2026, 10, 11),
                note: '시바스 리갈 12년이 첫 위스키 기록이었어요',
                changes: const <String>[],
                photoUrl: null,
              ),
            ],
      ),
    ),
    const KindTaste(kind: 'wine', records: 1, taste: null),
    KindTaste(
      kind: 'sake',
      records: 1,
      taste: TasteProfile(
        words: '맑고 향긋한',
        name: '다이긴조파',
        lookalike: '쌀을 많이 깎은 준마이 다이긴조',
        lookalikeNote: '멜론처럼 향긋하고, 끝이 깔끔하게 떨어져요.',
        headline: '향긋하고, 깔끔하게 떨어지는 맛',
        gauges: <TasteRange>[
          _range('단맛', '드라이', '스위트', 3, 3),
          _range('산미', '로우', '하이', 2, 2),
          _range('풍미', '담백함', '농후함', 2, 2),
          _range('바디', '라이트', '묵직함', 2, 2),
          _range('여운', '깔끔함', '깊은 여운', 2, 2),
        ],
        aromas: const <TasteAroma>[
          TasteAroma(key: 'melon', label: '멜론'),
          TasteAroma(key: 'pear', label: '배'),
          TasteAroma(key: 'apple', label: '사과'),
        ],
        moments: <TasteMoment>[
          TasteMoment(
            nickname: '맑고 향긋한 다이긴조파',
            recordedAt: DateTime(2026, 12, 1),
            note: '닷사이 45가 첫 사케 기록이었어요',
            changes: const <String>[],
            photoUrl: null,
          ),
        ],
      ),
    ),
  ],
);
