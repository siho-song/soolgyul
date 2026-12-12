/**
 * A card's help balloons: which of the words a card sets in bold (체리 향,
 * 산미, 떫은 조임) and of its 핵심 요약 tags (체리향, 떫은맛) open the
 * dictionary, and at which term. What a term's balloon shows is the
 * dictionary's (dictionary/term_help.ts); here a word of the card is matched
 * to its term. Nothing is stored: a card's words are looked up when it is
 * served, so every card, old ones included, carries the dictionary as it
 * stands.
 *
 * A bold word is one the writer chose for a sensation (writing/reasons.ts,
 * the aroma's short name) or a verdict (기분 좋은 매력, 부담);
 * only the former are in the dictionary, so a verdict stays plain.
 *
 * The 다음 술 가이드 is explained the same way: every word of a chip
 * (Merlot(메를로), dry, 생막걸리) and every gauge name (당도, 타닌) opens the
 * dictionary term that names it.
 */
import {
  drinkOfKind,
  kindKeyByName,
  plainName,
  type Term,
  termByKey,
  terms,
} from "../../record_reading/dictionary/dictionary.ts";
import {
  type TermHelp,
  termHelp,
} from "../../record_reading/dictionary/term_help.ts";
import { builtFromHelp } from "../../record_reading/dictionary/help_texts.ts";
import { aromaShort } from "./words.ts";
import type {
  TasteCardGuidePick,
  TasteCardParagraph,
  TasteCardTag,
  TasteCardTerm,
  TasteCardView,
} from "../service/types.ts";

/**
 * The words of taste and feel a card explains, to the term that explains
 * each. A word everyone knows (단맛, 산미, 떫은맛, 탄산, 깔끔한, 묵직한,
 * 열감) opens nothing, as the familiar aromas open nothing (the user's
 * decision, 2026-12-02). 타닌 is the substance and opens its own term, not
 * 떫음, the feel it gives.
 */
const SENSE_WORDS: Readonly<
  Record<string, readonly [type: string, key: string]>
> = {
  여운: ["axis", "finish_length"],
  "긴 여운": ["axis", "finish_length"],
  // A card written before 2026-11-16 says 잔향.
  잔향: ["axis", "finish_length"],
  끝맛: ["axis", "finish_cleanliness"],
  바디감: ["axis", "body"],
  타닌: ["texture", "tannin"],
  "피트·스모키 향": ["axis", "peat"],
};

/**
 * The ingredients a card explains: the ones whose name alone does not say
 * what they are. 쌀, 배, 꿀 open nothing.
 */
const UNFAMILIAR_INGREDIENTS: ReadonlySet<string> = new Set([
  "누룩",
  "코지",
  "백국",
  "황국",
  "맥아",
  "오마치 쌀",
  "홉",
]);

/** The kinds everyone knows by name: 레드 와인 or 막걸리 opens nothing, 준마이 긴조 does. */
const FAMILIAR_KINDS: ReadonlySet<string> = new Set([
  "레드 와인",
  "화이트 와인",
  "로제 와인",
  "스파클링 와인",
  "탁주",
  "약주",
  "청주",
  "과실주",
  "증류식 소주",
  "희석식 소주",
]);

/**
 * The guide's gauges by name, to the axis each one marks. 도수 has no term,
 * and neither do the label numbers a sake gauge is read from (일본주도, 산도):
 * 당도(주도) opens the sweetness it stands for.
 */
const GAUGE_AXIS: Readonly<Record<string, string>> = {
  당도: "sweetness",
  단맛: "sweetness",
  산도: "acidity",
  산미: "acidity",
  타닌: "astringency",
  바디: "body",
  탄산: "carbonation",
};

/** Words compare without spaces: the tag 체리향 is the text's 체리 향. */
const fold = (word: string) => word.replace(/\s+/g, "");

/**
 * The aromas a card explains. An aroma everyone knows by its name (자두,
 * 체리, 꿀, 장미) opens nothing (the user's review, 2026-11-22); these are
 * the ones whose name alone does not say what is smelled in a drink.
 */
const UNFAMILIAR_AROMAS: ReadonlySet<string> = new Set([
  "hop",
  "eucalyptus",
  "agave",
  "brioche",
  "malt",
  "creme_brulee",
  "toffee",
  "roasted",
  "cedar",
  "sandalwood",
  "cherry_wood",
  "oak",
  "peat",
  "smoke",
  "mineral",
  "saline",
  "wet_stone",
  "earth",
  "leather",
  "savory",
  "fermentation",
  "nuruk",
  "yeast",
  "ginjo_aroma",
  "clove",
  "coriander_seed",
  "juniper",
  "liquorice",
  "nutmeg",
  "sherry",
]);

/** Every word the card may set in bold or tag, to the term that explains it. */
const words = builtFromHelp((): ReadonlyMap<string, TermHelp> => {
  const map = new Map<string, TermHelp>();
  const put = (word: string, e: TermHelp | null) => {
    const key = fold(word);
    if (e && key.length > 1 && !map.has(key)) map.set(key, e);
  };
  for (const [word, [type, key]] of Object.entries(SENSE_WORDS)) {
    put(word, termHelp(termByKey(type, key)));
  }
  for (const t of terms("aroma", "aroma_family")) {
    if (!UNFAMILIAR_AROMAS.has(t.key)) continue;
    const e = termHelp(t);
    // 누룩·코지 향 is the 누룩 a reason names.
    for (
      const name of [aromaShort(t.key), t.names.ko, ...(t.names.aliases ?? [])]
    ) {
      put(name, e);
      put(`${name} 향`, e);
    }
  }
  return map;
});

/**
 * The explained words of a text, in the order they are set in bold, each
 * once. [kindKey] is the kind of the card's drink (red_wine): a place that
 * makes several kinds under one name (보르도) is explained as that one.
 */
export function textTerms(text: string, kindKey?: string): TasteCardTerm[] {
  const out: TasteCardTerm[] = [];
  for (const [, word] of text.matchAll(/\*\*(.+?)\*\*/g)) {
    if (out.some((t) => t.word === word)) continue;
    const sense = words().get(fold(word));
    if (sense) {
      out.push({ word, ...sense });
      continue;
    }
    // A cause of the bottle the reason names (말벡, 셰리 캐스크, 라프로익):
    // the dictionary row of that name, as the dictionary explains it.
    const e = causeTerm(word, kindKey);
    if (e) out.push({ word, ...e });
  }
  return out;
}

/**
 * What explains a word, as a name to tell two words of one explanation by
 * (여운 and 긴 여운 open the same balloon), or null when nothing explains it.
 */
export function explainedBy(word: string, kindKey?: string): string | null {
  const e = words().get(fold(word)) ?? causeTerm(word, kindKey);
  return e ? `${e.kind}:${e.label}` : null;
}

/** A tag's explanation, or null when the dictionary has none for it. */
export function tagTerm(label: string): TasteCardTerm | null {
  const word = fold(label);
  // A tag names the step too (묵직한바디감, 긴여운): it is explained by the
  // longest known word it ends on. A tag that names no explained word
  // (적은단맛, 강한떫은맛) opens nothing.
  const named = word.replace(/없음$/, "");
  for (let from = 0; from < named.length - 1; from++) {
    const e = words().get(named.slice(from));
    if (e) return { word: label, ...e };
  }
  return null;
}

/** A cask or method the guide names, by the name its chip opens with. */
const pickTerms = builtFromHelp((): ReadonlyMap<string, TermHelp> =>
  new Map(
    terms("process", "maturation").flatMap((t) => {
      const e = termHelp(t);
      return e ? [[t.names.ko, e] as const] : [];
    }),
  )
);

/**
 * A cask or method chip's explanation by its Korean name: 셰리 캐스크(Sherry
 * Cask) opens the dictionary's 셰리 캐스크. Kept for the cards stored before
 * a chip carried its words; [wordTerm] explains every word.
 */
export function pickTerm(keyword: string): TasteCardTerm | null {
  const e = pickTerms().get(keyword.replace(/\(.*\)$/, "").trim());
  return e ? { word: keyword, ...e } : null;
}

/* ------------------------------------------------------------ guide words */

/**
 * The types of term a guide chip or a reason can name. The order is also who
 * keeps a name two rows share: 샤블리 is the wine before it is the place, 라이
 * is the grain before it is the whisky made of it, and a wine named after its
 * grape (람브루스코) is the wine.
 */
const NAMED_TYPES = [
  "label_word",
  "regional_style",
  "grape",
  "process",
  "maturation",
  "ingredient",
  "kind",
  "region",
  "producer",
] as const;

const WORD_ROWS: readonly Term[] = NAMED_TYPES.flatMap((type) => terms(type));

/** Label words compare without case, spaces, hyphens or accents: Pét-Nat is pet nat. */
const foldLabel = (word: string) =>
  word.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase()
    .replace(/[\s\-‐–]/g, "").replace(/[’`]/g, "'");

/** 산지오베제(키안티·브루넬로) is named 산지오베제. */
const bare = (name: string) => name.replace(/\(.*\)$/, "").trim();

/** A grape or an ingredient of two names answers to both and to each: 시라·쉬라즈, Syrah·Shiraz. */
const TWO_NAMED: ReadonlySet<string> = new Set(["grape", "ingredient"]);
const eachName = (t: Term, name: string | undefined) =>
  name && TWO_NAMED.has(t.type) ? [name, ...name.split("·")] : [name];

const labelWords = (t: Term) => t.label_words ?? [];
const isCaskOrMethod = (t: Term) =>
  t.type === "process" || t.type === "maturation";

/**
 * What names a row, surest first: its Korean name, its label spelling (a
 * cask's or a method's is its first label word), its other names, the other
 * words a label prints for a cask or method, then the spellings it is
 * matched by. A word two rows answer to goes to the surer naming, then to
 * the earlier type. The label words of a kind, a grape or a regional style
 * name no row: they are what such a bottle may also print (스파클링 와인
 * lists demi-sec, 샤르도네 lists Chablis), not what the row is called.
 */
const NAMINGS: readonly ((t: Term) => (string | undefined)[])[] = [
  // 난부 토지(南部杜氏) 스타일 is written 난부 토지 스타일 in a sentence.
  (t) => [t.names.ko, ...eachName(t, bare(t.names.ko)), plainName(t.names.ko)],
  (t) => eachName(t, t.names.label),
  (t) => isCaskOrMethod(t) ? [labelWords(t)[0]] : [],
  (t) => [t.names.en, ...(t.names.aliases ?? [])],
  (t) => isCaskOrMethod(t) ? labelWords(t) : [],
  (t) => t.names.label_patterns ?? [],
];

type Named = { sureness: number; entry: TermHelp; term: Term };

const wordTerms = builtFromHelp((): ReadonlyMap<string, Named> => {
  const map = new Map<string, Named>();
  const explained = WORD_ROWS.flatMap((t) => {
    const e = termHelp(t);
    return e ? [[t, e] as const] : [];
  });
  NAMINGS.forEach((naming, sureness) => {
    for (const [term, e] of explained) {
      for (const name of naming(term)) {
        const key = name ? foldLabel(name) : "";
        if (key && !map.has(key)) map.set(key, { sureness, entry: e, term });
      }
    }
  });
  return map;
});

/**
 * The spellings a chip word may be looked up by: itself, and both sides of
 * 원어(한글). Quotes and the chip's own 표기 are not part of the word:
 * 'Bourbon Cask' 표기, 원재료명 '찹쌀' 표기.
 */
function spellings(text: string): string[] {
  const plain = text.trim().replace(/\s*표기(가 없는 것)?$/, "").trim();
  const word = plain.match(/^(?:[^'‘]*\s)?['‘](.+)['’]$/)?.[1] ?? plain;
  const pair = word.match(/^(.+?)\s*\(([^()]+)\)$/);
  return pair ? [word, pair[1], pair[2]] : [word];
}

function namedRow(spelled: readonly string[]): Named | null {
  let found: Named | undefined;
  for (const s of spelled) {
    const hit = wordTerms().get(foldLabel(s));
    if (hit && (!found || hit.sureness < found.sureness)) found = hit;
  }
  return found ?? null;
}

const named = (spelled: readonly string[]): TermHelp | null =>
  namedRow(spelled)?.entry ?? null;

/** The regional styles of one name, a place's red, white and sparkling among them. */
const STYLES_NAMED: ReadonlyMap<string, readonly Term[]> = (() => {
  const map = new Map<string, Term[]>();
  for (const t of terms("regional_style")) {
    const name = foldLabel(bare(t.names.ko));
    map.set(name, [...(map.get(name) ?? []), t]);
  }
  return map;
})();

/** The style of that name that is a drink of the kind, when the name has one. */
function styleOfKind(word: string, kindKey?: string): Term | null {
  const all = kindKey ? STYLES_NAMED.get(foldLabel(word)) : undefined;
  if (!all) return null;
  return all.find((t) => t.kind_key === kindKey) ??
    all.find((t) => t.kind_keys?.includes(kindKey!)) ?? null;
}

/**
 * The explanation of one word of a guide chip, however the chip writes it:
 * Merlot(메를로), 메를로, Sherry Cask(셰리 캐스크), 'Bourbon Cask', 생막걸리,
 * Triple Distilled. A number on a label is read as any number: '15 Years'
 * and '18 Years' open the same 숙성 연수.
 */
export function wordTerm(text: string): TasteCardTerm | null {
  const spelled = spellings(text);
  const e = named(spelled) ??
    named(spelled.map((s) => s.replace(/\d+/g, "0")));
  return e ? { word: text, ...e } : null;
}

/** Whether a cause's row needs explaining: an ingredient or a kind only when its name alone does not say what it is. */
function unfamiliar(term: Term): boolean {
  if (term.type === "ingredient") {
    return UNFAMILIAR_INGREDIENTS.has(term.names.ko);
  }
  if (term.type === "kind") return !FAMILIAR_KINDS.has(term.names.ko);
  return true;
}

/** A cause's explanation by the name the text gives it; a verdict (부담) names no row. */
function causeTerm(word: string, kindKey?: string): TermHelp | null {
  const hit = namedRow([word]);
  if (!hit || !unfamiliar(hit.term)) return null;
  // A place is explained as the card's drink tells it, or not at all; a
  // wine's style of that name (빅토리아's red) is not what a whisky card means.
  const drink = kindKey ? drinkOfKind(kindKey) : null;
  const otherDrinks = hit.term.type === "regional_style" && drink &&
    drinkOfKind(hit.term.kind_key ?? "") !== drink;
  if (drink && (hit.term.type === "region" || otherDrinks)) {
    const place = hit.term.type === "region"
      ? hit.term
      : terms("region").find((t) => t.names.ko === bare(word));
    return place ? termHelp(place, drink) : null;
  }
  if (hit.term.type !== "regional_style") return hit.entry;
  const own = styleOfKind(word, kindKey);
  return own && own !== hit.term ? termHelp(own) ?? hit.entry : hit.entry;
}

/** A gauge name's explanation: 당도, 타닌, 산미(산도). 도수 has none. */
export function levelTerm(label: string): TasteCardTerm | null {
  const e = termHelp(termByKey("axis", GAUGE_AXIS[bare(label)]));
  return e ? { word: label, ...e } : null;
}

/**
 * A chip with every word explained. Its own term is its first word's, for an
 * app that reads one per chip; a card stored before chips carried words is
 * explained by its keyword.
 */
function withPickTerms(pick: TasteCardGuidePick): TasteCardGuidePick {
  if (!pick.words) {
    return { ...pick, term: pickTerm(pick.keyword) ?? wordTerm(pick.keyword) };
  }
  const words = pick.words.map((w) => ({ ...w, term: wordTerm(w.text) }));
  return { ...pick, words, term: words[0]?.term ?? null };
}

/** The view with its paragraphs', tags', guide chips' and gauges' explanations attached. */
export function withCardTerms(view: TasteCardView): TasteCardView {
  // The kind of the card's drink. A stored card keeps only the kind's name,
  // which the card took from the dictionary (레드 와인), so the name finds it.
  const kindKey = kindKeyByName(
    (view.product as { style_label?: string | null } | undefined)?.style_label,
  ) ?? undefined;
  const explain = (paragraphs: TasteCardParagraph[]) =>
    paragraphs.map((p) => ({ ...p, terms: textTerms(p.text, kindKey) }));
  const tags = view.bite.tags.map((t): TasteCardTag => ({
    ...t,
    term: tagTerm(t.label),
  }));
  const guide = view.bite.guide && {
    ...view.bite.guide,
    picks: view.bite.guide.picks.map(withPickTerms),
    levels: view.bite.guide.levels?.map((l) => ({
      ...l,
      term: levelTerm(l.label),
    })),
  };
  // 다음 방향 left the card: the lines an older card stored are not served.
  const { next: _stored, ...bite } = view.bite;
  return {
    ...view,
    bite: { ...bite, tags, guide },
    positive: explain(view.positive),
    burden: explain(view.burden),
    balanced: explain(view.balanced),
  };
}
