/// What a gauge's row says once a step is chosen, in everyday words, by the
/// kind of drink and the axis, from step 1 to 5.
///
/// They are the app's own way of saying the server's steps: the stored
/// answer names the axis and the step, and the published questionnaire
/// keeps its own terms.
library;

/// The kinds the words are written for.
enum GaugeWordKind { whisky, wine, sake, traditional, soju }

/// The five steps' words of [axis] for [kind]; null for an axis the kind is
/// not asked.
List<String>? gaugeStepWords(GaugeWordKind kind, String axis) =>
    _words[kind]![axis];

const _words = <GaugeWordKind, Map<String, List<String>>>{
  GaugeWordKind.whisky: {
    'sweetness': ['거의 안 달아요', '살짝 달아요', '은은하게 달아요', '꽤 달콤해요', '아주 진하게 달아요'],
    'body': ['물처럼 가벼워요', '가볍게 넘어가요', '적당히 부드러워요', '꽤 묵직해요', '입안이 꽉 차게 무거워요'],
    'spice': [
      '거의 안 따가워요',
      '살짝 따뜻한 느낌이에요',
      '적당히 알싸해요',
      '꽤 톡 쏴요',
      '확 올라올 만큼 강해요',
    ],
    'peat': [
      '연기 향 거의 없어요',
      '연기 향이 스쳐요',
      '연기 향이 꽤 나요',
      '연기 향이 진해요',
      '연기 향이 아주 강해요',
    ],
    'finish_length': ['금방 사라져요', '짧게 남아요', '적당히 이어져요', '꽤 오래 남아요', '한참 동안 남아요'],
    'finish_character': [
      '아주 깔끔해요',
      '담백하게 떨어져요',
      '무난하게 어우러져요',
      '알싸하게 남아요',
      '연기·나무 향이 진하게 남아요',
    ],
  },
  GaugeWordKind.wine: {
    'sweetness': ['거의 안 달아요', '살짝 달아요', '적당히 달아요', '꽤 달콤해요', '디저트처럼 달아요'],
    'acidity': ['거의 안 셔요', '살짝 상큼해요', '적당히 상큼해요', '꽤 새콤해요', '입이 찌릿할 만큼 셔요'],
    'body': ['물처럼 가벼워요', '가볍게 넘어가요', '가볍지도 무겁지도 않아요', '꽤 묵직해요', '아주 진하고 무거워요'],
    'tannin': ['거의 안 떫어요', '살짝 떫어요', '적당히 떫어요', '꽤 떫고 탄탄해요', '입안이 쪼그라들 만큼 떫어요'],
    'sparkling': [
      '기포가 거의 없어요',
      '잔잔하게 톡톡해요',
      '적당히 탄산감 있어요',
      '꽤 톡 쏴요',
      '아주 시원하게 터져요',
    ],
    'finish_length': [
      '금방 사라져요',
      '짧게 남아요',
      '적당히 이어져요',
      '꽤 오래 남아요',
      '입안에 한참 남아요',
    ],
    'finish_character': [
      '아주 깔끔해요',
      '산뜻하게 드라이해요',
      '무난하게 어우러져요',
      '과실 맛이 남아요',
      '달콤하고 진하게 남아요',
    ],
  },
  GaugeWordKind.sake: {
    'sweetness': ['거의 안 달아요', '살짝 달아요', '단맛과 드라이함 중간이에요', '꽤 달콤해요', '아주 달콤해요'],
    'acidity': ['거의 안 셔요', '살짝 상큼해요', '적당히 또렷해요', '꽤 상큼해요', '확 깨울 만큼 상큼해요'],
    'umami': ['맑고 연해요', '은은하게 느껴져요', '적당히 진해요', '꽤 깊고 진해요', '아주 꽉 차게 진해요'],
    'body': ['물처럼 가벼워요', '가볍게 넘어가요', '적당히 부드러워요', '꽤 묵직해요', '진득하고 무거워요'],
    'finish_length': [
      '칼같이 금방 끝나요',
      '짧고 깔끔해요',
      '적당히 이어져요',
      '꽤 오래 남아요',
      '진한 맛이 오래 남아요',
    ],
    'finish_character': [
      '맑고 투명해요',
      '깔끔하게 떨어져요',
      '무난하게 어우러져요',
      '깊은 쌀 맛이 남아요',
      '묵직한 맛이 오래 남아요',
    ],
  },
  GaugeWordKind.traditional: {
    'sweetness': ['거의 안 달아요', '살짝 달아요', '부담 없이 달아요', '꽤 달콤해요', '아주 진하게 달아요'],
    'acidity': ['거의 안 셔요', '살짝 새콤해요', '새콤달콤 적당해요', '꽤 상큼해요', '확 깨울 만큼 셔요'],
    'body': ['물처럼 맑아요', '가볍게 넘어가요', '적당히 부드러워요', '우유처럼 부드러워요', '꽤 걸쭉하고 진득해요'],
    'sparkling': ['기포가 거의 없어요', '살짝 톡톡해요', '적당히 시원해요', '꽤 톡 쏴요', '아주 강하게 쏴요'],
    'finish_length': [
      '개운하게 금방 끝나요',
      '짧고 가벼워요',
      '적당히 구수하게 남아요',
      '꽤 오래 남아요',
      '진한 끝맛이 오래 남아요',
    ],
    'finish_character': [
      '아주 개운해요',
      '담백하게 떨어져요',
      '무난하게 어우러져요',
      '구수하게 남아요',
      '달콤하고 진하게 남아요',
    ],
  },
  GaugeWordKind.soju: {
    'sweetness': ['거의 안 달아요', '살짝 달아요', '은은하게 달아요', '꽤 달콤해요', '꿀처럼 진하게 달아요'],
    'body': ['물처럼 가벼워요', '가볍게 넘어가요', '적당히 부드러워요', '꽤 묵직해요', '입안이 꽉 차게 무거워요'],
    'spice': [
      '거의 안 따가워요',
      '살짝 따뜻한 느낌이에요',
      '적당히 알싸해요',
      '꽤 톡 쏴요',
      '확 올라올 만큼 강해요',
    ],
    'finish_length': [
      '개운하게 금방 끝나요',
      '짧고 가벼워요',
      '적당히 구수하게 남아요',
      '꽤 오래 남아요',
      '진한 끝맛이 오래 남아요',
    ],
    'finish_character': [
      '아주 개운해요',
      '담백하게 떨어져요',
      '무난하게 어우러져요',
      '구수하게 남아요',
      '달콤하고 진하게 남아요',
    ],
  },
};
