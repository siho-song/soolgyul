/**
 * How a member's taste is said: the word of each side of a gauge, in the
 * forms a nickname (달콤하고 묵직한), a headline (꽤 달콤하고, 오래 남는 맛)
 * and a change (더 묵직해요) need.
 */
import type { GaugeAxis } from "../../record_reading/facts/facts.ts";

/** What a taste is spoken of by: a gauge, or what the picked aromas have in common. */
export type TasteTopic = GaugeAxis | "fragrant" | "savoury";

export type TasteWord = {
  /** Before another word: 달콤하고. */
  join: string;
  /** Before what it describes: 달콤한. */
  end: string;
  /** The second half of a headline: 오래 남는 (맛). */
  phrase: string;
  /** Said of a taste that moved this way: 더 묵직해요. */
  more: string;
  /** The word reads well after 꽤. */
  very?: true;
};

const word = (
  join: string,
  end: string,
  phrase: string,
  more: string,
  very = false,
): TasteWord => ({ join, end, phrase, more, ...(very ? { very } : {}) });

type Sides = { high: TasteWord; low: TasteWord | null };

/** In the order a tie is settled: what the mouth says first. A smell has one side. */
const WORDS: Readonly<Partial<Record<TasteTopic, Sides>>> = {
  peat: {
    high: word(
      "스모키하고",
      "스모키한",
      "연기 향이 감도는",
      "더 스모키해요",
      true,
    ),
    low: null,
  },
  sweetness: {
    high: word("달콤하고", "달콤한", "달콤하게 감기는", "더 달콤해요", true),
    low: word(
      "드라이하고",
      "드라이한",
      "달지 않고 담백한",
      "더 드라이해요",
      true,
    ),
  },
  acidity: {
    high: word("상큼하고", "상큼한", "상큼하게 깨우는", "더 상큼해요", true),
    low: word("둥글고", "둥근", "시지 않고 둥근", "더 둥글어요"),
  },
  sparkling: {
    high: word("톡 쏘고", "톡 쏘는", "시원하게 톡 쏘는", "더 톡 쏴요"),
    low: null,
  },
  body: {
    high: word("묵직하고", "묵직한", "입안을 채우는", "더 묵직해요", true),
    low: word("가볍고", "가벼운", "가볍게 넘어가는", "더 가벼워요"),
  },
  tannin: {
    high: word("탄탄하고", "탄탄한", "탄탄하게 조이는", "더 탄탄해요", true),
    low: word("부드럽고", "부드러운", "부드럽게 감기는", "더 부드러워요"),
  },
  spice: {
    high: word("알싸하고", "알싸한", "알싸하게 올라오는", "더 알싸해요", true),
    low: word("순하고", "순한", "순하게 넘어가는", "더 순해요"),
  },
  umami: {
    high: word("진하고", "진한", "감칠맛이 깊은", "더 진해요", true),
    low: word("맑고", "맑은", "맑게 떨어지는", "더 맑아요"),
  },
  fragrant: {
    high: word("향긋하고", "향긋한", "향긋하게 피어나는", "더 향긋해요"),
    low: null,
  },
  savoury: {
    high: word("구수하고", "구수한", "구수하게 감도는", "더 구수해요"),
    low: null,
  },
  finish_length: {
    high: word("여운이 길고", "여운이 긴", "오래 남는", "더 오래 남아요"),
    low: word("깔끔하고", "깔끔한", "깔끔하게 떨어지는", "더 깔끔해요"),
  },
};

/** A Korean drink's own words: its acidity is 새콤함, and a takju's 질감 runs from 가벼움 to 걸쭉함. */
const TRADITIONAL: typeof WORDS = {
  acidity: {
    high: word("새콤하고", "새콤한", "새콤하게 깨우는", "더 새콤해요", true),
    low: WORDS.acidity!.low,
  },
};
const TAKJU: typeof WORDS = {
  ...TRADITIONAL,
  body: {
    high: word("걸쭉하고", "걸쭉한", "걸쭉하게 감기는", "더 걸쭉해요", true),
    low: WORDS.body!.low,
  },
};

export const TOPICS = Object.keys(WORDS) as readonly TasteTopic[];

export type Side = "high" | "low";

/** The word of [topic]'s [side] for the group of kinds [group]; null where that side says nothing (no smoke). */
export function tasteWord(
  topic: TasteTopic,
  side: Side,
  category: string,
  group: string,
): TasteWord | null {
  const own = group === "takju"
    ? TAKJU
    : category === "korean_traditional"
    ? TRADITIONAL
    : null;
  return (own?.[topic] ?? WORDS[topic])?.[side] ?? null;
}

/** A taste that leans to no side. */
export const EVEN = {
  nickname: "균형 잡힌",
  headline: "어느 쪽으로도 치우치지 않은 맛",
} as const;
