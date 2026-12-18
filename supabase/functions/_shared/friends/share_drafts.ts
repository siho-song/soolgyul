/**
 * The first draft of the words a member sends with a recommendation: one
 * homage to a famous movie line, picked at random among all the lines, with the slot {…} filled by the drink's own kind word. The
 * server decides the draft; the app only shows it, and what the sender sends
 * is only what they write.
 */
import { josa } from "../korean.ts";

/** The slot a line leaves for the drink's kind word. */
export const SLOT = "{…}";

export type DraftLine = {
  /** The line with {…} for the kind word and {으로} {이야} {과} {이나} for the particle after it. */
  text: string;
  /** The film, kept for reference only; never shown. */
  movie: string;
};

export const DRAFT_LINES: readonly DraftLine[] = [
  { text: "묻고 {…}{으로} 가.", movie: "타짜" },
  {
    text: "어이, 젊은 친구. 신사답게 {…} 한 잔 하고 가.",
    movie: "타짜",
  },
  {
    text: "이거 마시면 오늘부터 {…} 입문하는 거다?",
    movie: "내 머리 속의 지우개",
  },
  {
    text: "어떻게 입맛이 변하니? 이거 마시면 변해.",
    movie: "봄날은 간다",
  },
  {
    text: "파란 약은 늘 마시던 술, 빨간 약은 이 {…}{이야}.",
    movie: "매트릭스",
  },
  {
    text: "모히또 가서 {…} 한 잔 할까?",
    movie: "내부자들",
  },
  {
    text: "왜 그렇게 심각해? 가볍게 {…} 한 잔 해.",
    movie: "다크 나이트",
  },
  {
    text: "좋은 술은 좀 마시고 다니냐? 오늘은 {…} 한 잔 해.",
    movie: "살인의 추억",
  },
  {
    text: "아직 한 잔 남았다. 오늘 마무리는 이 {…}{으로}.",
    movie: "아저씨",
  },
  {
    text: "당신 눈동자에 건배. 오늘은 이 {…}{으로}.",
    movie: "카사블랑카",
  },
  {
    text: "갈 땐 가더라도 {…} 한 잔 정도는 괜찮잖아?",
    movie: "신세계",
  },
  {
    text: "거, {…} 한 잔 딱 마시기 좋은 날씨네.",
    movie: "신세계",
  },
  {
    text: "가장 완벽한 계획은 무계획이야. 오늘은 그냥 이 {…} 마셔.",
    movie: "기생충",
  },
  {
    text: "우린 답을 찾을 거야, 늘 그랬듯이. 오늘 밤 답은 이 {…}.",
    movie: "인터스텔라",
  },
  {
    text: "내일은 내일의 태양이 뜬다. 오늘은 이 {…}{이나} 마시자.",
    movie: "바람과 함께 사라지다",
  },
  {
    text: "카르페 디엠. 오늘을 즐겨, 이 {…}{과} 함께.",
    movie: "죽은 시인의 사회",
  },
];

const GENERAL_NAME: Readonly<Record<string, string>> = {
  whisky: "위스키",
  red_wine: "레드 와인",
  white_wine: "화이트 와인",
  sparkling_wine: "스파클링 와인",
  sake: "사케",
  korean_traditional: "전통주",
};

type DraftDrink = {
  category: string;
  category_key: string;
  style_key: string | null;
  style_label: string | null;
};

/**
 * The name people call a style by, where the catalog's style label reads
 * stiff inside a line; a style not here keeps its label.
 */
const CALL_NAME: Readonly<Record<string, string>> = {
  takju: "막걸리",
  single_malt_whisky: "싱글몰트",
};

/**
 * The drink's own kind word: what people call its style, else its style
 * label, else the kind's general name. Every sake is just 사케: its grade
 * (준마이 다이긴죠, 혼조조…) is too long and too unfamiliar for a line.
 */
export function kindWord(drink: DraftDrink): string {
  if (drink.category === "sake" || drink.category_key === "sake") {
    return "사케";
  }
  const called = drink.style_key ? CALL_NAME[drink.style_key] : undefined;
  if (called) return called;
  if (drink.style_label) return drink.style_label;
  if (drink.style_key === "rose_wine") return "로제 와인";
  if (drink.style_key?.endsWith("_wine")) return "와인";
  return GENERAL_NAME[drink.category] ?? GENERAL_NAME[drink.category_key] ??
    "술";
}

/** A line with the slot filled by [word] and its particle fitted to that word. */
export function fillLine(line: DraftLine, word: string): string {
  return josa(line.text.replace(SLOT, word));
}

/**
 * The draft for [drink]: one of all the lines, chosen uniformly by [random]
 * (a number in [0, 1)), whatever the drink's kind, with its own kind word in
 * the slot.
 */
export function draftFor(
  drink: DraftDrink,
  random: () => number = Math.random,
): string {
  const index = Math.min(
    DRAFT_LINES.length - 1,
    Math.floor(random() * DRAFT_LINES.length),
  );
  return fillLine(DRAFT_LINES[index], kindWord(drink));
}
