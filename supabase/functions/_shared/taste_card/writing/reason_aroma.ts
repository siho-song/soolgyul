/** An aroma as a reason: where it comes from. */
import type { Cause } from "../evidence/evidence.ts";
import { aromaEffect } from "../../record_reading/facts/aroma_effects.ts";
import { scentPhrase, short } from "./words.ts";
import {
  giver,
  namedByPlace,
  ofStyleOnly,
  placed,
  what,
  word,
} from "./reason_causes.ts";
import { grapeByKey } from "../../record_reading/dictionary/dictionary.ts";
import { type Card, type Told } from "./reason_told.ts";
import { aromaLabel } from "./reason_words.ts";

/**
 * Where an aroma comes from, before 향이에요, as the dictionary's row says it
 * comes: in the row's own words where it has them (빵 발효에 쓰는 효모와 함께
 * 병에서 오래 숙성돼 구수해진), else by the origin it lists the aroma under
 * (**피노 누아** 와인이 오래 숙성되며 깊어져 생기는). A name alone is no
 * reason (○○ 품종에서 자주 나타나는, ○○의 포도에서 자주 나타나는): nothing
 * is said, and the kind's usual cause is told in its place where there is
 * one. The wording is the user's (res/code_artifact.md, 2026-11-26): a
 * sentence must show why the aroma follows to one who has never studied
 * drinks. The row's own words are said even when they name the aroma again
 * (피트 향은 피트를 태운 연기로 말린 보리를 써서 생기는), for they explain
 * it; a short form that only says the thing twice (오크통에서 우러난 오크 향,
 * 쌀에서 나는 쌀 향: the user's review, 2026-11-21) is not said.
 */
export function aromaFrom(c: Cause, aroma: string, card: Card): string {
  // The row lists the aroma and tells nothing of it: 귀부's sweetness does
  // not explain a 시트러스 (the returned review, res/2 (1).md, 2026-11-27).
  if (c.aroma_how === "") return "";
  if (c.aroma_how) return aromaSource(c, card);
  if (short(aroma).includes(c.ko) || c.ko.includes(short(aroma))) return "";
  // 위스키의 주원료인 곡물에서 우러나는 곡물 향 and 곰팡이와 효모가 함께
  // 발효하며 만들어 내는 발효 향 tell what the drink is made of and how: the
  // user's own sentences, kept.
  const twice = (from: string) =>
    !TELLS.some((end) => from.endsWith(end)) &&
    short(aroma).split("·").some((part) => from.includes(part));
  const from = aromaSource(c, card);
  if (!twice(from)) return from;
  // 나무 향은 … 나무 내음이 만든 향 says the wood twice: the short words.
  const shortly = aromaSource(c, card, true);
  return twice(shortly) ? "" : shortly;
}

const GRAIN = "주원료인 곡물에서 우러나는";
const NURUK =
  "빚을 때 곡물에 띄운 곰팡이와 효모가 함께 발효하며 만들어 내는 구수하고 시큼한";
const TELLS = [GRAIN, NURUK];

/** A cask, a way of making, an ingredient, a label word: the cause is the thing itself. */
const THINGS = ["cask", "ingredient", "making", "label_word", "age"];

/**
 * A grape in the climate its row names the aroma in (the returned review,
 * res/3_1_109 (1).md, 2026-11-27): what the climate does to the grape.
 */
const GROWN: Readonly<
  Record<"cool" | "warm" | "hot", (grape: string) => string>
> = {
  cool: (grape) =>
    `서늘한 곳에서 천천히 익으며 풋풋하고 상큼한 기운을 간직한 ${grape} 품종에서 오는`,
  warm: (grape) =>
    `따뜻한 햇볕을 듬뿍 받고 푹 익으며 달큰하고 진한 기운이 오른 ${grape} 품종에서 오는`,
  hot: (grape) =>
    `더운 햇살 아래 당분이 꽉 차고 농익은 ${grape} 품종을 발효할 때 피어나는`,
};

/**
 * Whether a grape's row says its own aroma is faint (샤르도네, 트레비아노):
 * such a grape is not said to be rich in aroma.
 */
const faintGrape = (key: string): boolean =>
  grapeByKey(key)?.taste?.aroma_intensity?.level === "low";

/** Casks that held a wine before the whisky. */
const HELD_WINE = ["셰리 캐스크", "포트 캐스크", "와인 캐스크"];
const MIZUNARA = "미즈나라 오크";
const NEW_OAK = "새 오크통";

/**
 * The casks a house mostly ages in, with what is true of the cask itself:
 * a sherry or port cask held a rich wine, a mizunara cask is of Japanese
 * oak. Of any other cask only that the house uses it.
 */
function houseCasks(c: Cause, names: readonly string[], shortly: boolean) {
  const casks = names.map((name) => `**${name}**`).join("{과} ");
  const house = what(c);
  if (shortly) return `${house}{이} 숙성에 주로 쓰는 ${casks}에서 우러난`;
  // A new cask is charred or toasted inside before it is filled.
  if (names.length === 1 && names[0] === NEW_OAK) {
    return `${house}에서 안쪽을 불에 구운 새 오크통에 숙성하며 나무 결에서 배어 나온`;
  }
  if (names.length === 1 && names[0] === MIZUNARA) {
    return `${house}{이} 숙성에 주로 쓰는 일본산 물참나무 통(${casks})에서 우러난 그윽한`;
  }
  if (
    names.length === 1 && names[0] !== "와인 캐스크" &&
    HELD_WINE.includes(names[0])
  ) {
    return `${house}{이} 숙성에 쓰는 진한 와인을 담았던 ${casks}에서 깊게 배어 나온`;
  }
  if (names.length > 1 && names.every((name) => HELD_WINE.includes(name))) {
    return `${house}{이} 숙성에 쓰는 진한 와인을 담았던 ${casks}의 나무 결에서 배어 나온`;
  }
  return `${house}{이} 숙성에 주로 쓰는 ${casks}에서 우러난`;
}

/** The drink of the name: **부르고뉴** 레드 와인, **피노 누아** 와인, **준마이**. */
const drinkOf = (c: Cause, card: Card): string =>
  c.factor === "grape"
    ? `${word(c)} 와인`
    : namedByPlace(c)
    ? `${word(c)} ${card.kind}`
    : c.factor === "producer"
    ? `${what(c)}의 ${card.kind}`
    : word(c);

/**
 * Where the aroma comes from with what the dictionary says more of it: how,
 * in the row's own words (**샤르도네** 와인이 유산균 발효를 거치면서 우유나
 * 버터처럼 고소해진); the casks a house mostly ages in; the climate the
 * grape's row names the aroma in (서늘한 곳에서 천천히 익으며 … **샤르도네**
 * 품종에서 오는). Only what leads to the aroma: no rock, hill or person.
 * `shortly` gives the short words of a cask (오크통에서 우러난) for an aroma
 * the long ones would name twice.
 */
export function aromaSource(c: Cause, card: Card, shortly = false): string {
  if (THINGS.includes(c.factor)) {
    return c.aroma_how ?? plainSource(c, card, shortly);
  }
  // The row's own words before the casks of the house: they say more.
  if (c.aroma_how) return named(c.aroma_how, drinkOf(c, card), what(c));
  if (c.aroma_casks?.length) return houseCasks(c, c.aroma_casks, shortly);
  if (c.factor === "grape" && c.aroma_climate) {
    return GROWN[c.aroma_climate](word(c));
  }
  return plainSource(c, card, shortly);
}

/**
 * The row's words after the drink's name (**샤르도네** 와인이 유산균 발효를
 * …), or around it where they say where it stands: … 포도로 빚은 {술}의,
 * {술}에 버번 통의 … 내음이 함께 밴; {곳} is the place or the house itself
 * (**포 로지스** 증류소에서 …). Words with a subject of their own read as two
 * subjects after 와인이.
 */
const named = (how: string, drink: string, house: string): string =>
  how.includes("{술}") || how.includes("{곳}")
    ? how.replace("{술}", drink).replace("{곳}", house)
    : `${drink}{이} ${how}`;

/** Where the aroma comes from by the origin the row lists it under alone. */
function plainSource(c: Cause, card: Card, shortly: boolean): string {
  if (c.factor === "cask") return `${word(c)}에서 숙성하는 동안 우러난`;
  // 꿀 향은 '무알뢰'에서 오는 read the quotes as part of the cause.
  if (c.factor === "label_word") return `${word(c)}에서 오는`;
  if (THINGS.includes(c.factor)) return `${giver(c)}에서 오는`;
  const drink = drinkOf(c, card);
  const landless = c.factor === "grape" || c.factor === "kind";
  switch (c.aroma_source) {
    case "material":
    case "ripeness":
      return c.factor === "grape"
        // The grape's own aromas, kept in its skin and flesh and set free as
        // it ferments (res/3_1_109 (1).md); not said of a grape whose row
        // says it has little aroma of its own, of which nothing is said.
        ? faintGrape(c.key)
          ? ""
          : `껍질과 과육에 향긋한 기운이 풍부한 ${
            word(c)
          } 품종을 발효할 때 피어나는`
        : c.factor === "producer"
        // 위스키 증류소의 양조 과정 is not said: a spirit is distilled.
        ? `${what(c)}의 원료와 ${
          card.wine || card.brewed ? "양조" : "발효·증류"
        } 과정에서 비롯된`
        : card.wine
        // A style with a place of its own that is not named as the place
        // (샴페인, 토카이 아수): what its grapes ripened in.
        ? placed(c) && what(c) === word(c)
          ? `${what(c)}의 기후와 흙을 머금고 익은 포도를 발효할 때 피어나는`
          : ""
        // 위스키의 주원료인 곡물. Of a brewed drink only 주원료에서 우러나는
        // could be said, which names nothing (the returned review,
        // 2026-11-27): nothing is said.
        : card.brewed
        ? ""
        : `${what(c)}의 ${GRAIN}`;
    case "nuruk":
      return `${drink}{을} ${NURUK}`;
    case "ageing":
      // A whisky ages in oak, whatever else is true of its house.
      return c.factor === "producer" && !card.wine && !card.brewed
        ? `${drink}{이} 오크통에서 오래 숙성되며 농축된 당분과 과일 기운이 어우러진`
        : `${drink}{이} 오래 숙성되며 깊어져 생기는`;
    case "cask":
      if (c.factor === "producer") {
        // Every cask is toasted or charred inside; a house the dictionary
        // names as a distillery keeps the short words.
        return shortly || what(c) !== word(c)
          ? `${what(c)}{이} 숙성에 쓰는 오크통에서 우러난`
          : `${
            what(c)
          }{이} 숙성에 쓰는 불에 구운 오크통에서 나무 당분이 녹아나와 배어든`;
      }
      if (shortly) return `${drink}{을} 숙성하는 오크통에서 우러난`;
      return c.factor === "grape"
        ? `${drink}{을} 안쪽이 구워진 오크통에서 오래 숙성하며 그을린 나무 내음이 배어든`
        : `${drink}{을} 안쪽이 구워진 오크통에 숙성하며 배어든 달큰하고 고소한 나무 내음이 만든`;
    case "yeast":
      return `${drink}{이} 발효할 때 자연스럽게 생기는`;
    // ○○를 빚는 과정에서 생기는 names no step of the making (the returned
    // review, 2026-11-27): nothing is said where the row has no words.
    case "process":
      return "";
    // A grape or a kind of drink has no ground of its own (리슬링 품종의
    // 토양): nothing is said of where it comes from. Nor of an aroma filed
    // under a place's surroundings, which names no reason.
    case "soil":
      return landless ? "" : `${what(c)}의 토양 특성에서 비롯된`;
    default:
      return "";
  }
}

/**
 * The cause an aroma is told by. A place that carries it gives way to the
 * bottle's grape when the grape carries it too: the earth of a Burgundy is
 * as common in a Pinot Noir from elsewhere, so it is the grape's.
 */
export const aromaCause = (
  told: Cause | null,
  causes: readonly Cause[],
): Cause | null =>
  told?.factor === "region_style"
    ? causes.find((c) => c.factor === "grape") ?? told
    : told;

/**
 * An aroma: where it comes from, and nothing after it. How it sat in the
 * glass and why the reader liked or minded it are not known from an answer
 * of liked or minded; a sentence saying it guessed (가볍게만 스치면서 …
 * 허전하게, 지나치게 강하게 앞서면서 …), and where the aroma comes from is
 * already what it is (the user's decision, 2026-12-01). Where it comes from is what the bottle's own rows say (its grape, its
 * place, its house, its casks); where they say nothing, what the aroma
 * usually comes from in a bottle of its kind (블렌디드 위스키의 **건포도
 * 향**은 보통 …). With neither there is no reason to give, and nothing is
 * told: how it sat in the glass alone is not what the taste is made of (the
 * user's review, 2026-11-28).
 */
export function tellAroma(
  key: string,
  cause: Cause | null,
  card: Card,
): Told | null {
  const aroma = `**${scentPhrase(short(key))}**`;
  // 이 레드 와인은 레드 와인 특유의 … says the kind twice.
  const own = cause && cause.ko !== card.kind
    ? aromaFrom(cause, key, card)
    : "";
  // Of the kind where the bottle's rows tell nothing; of the style's wine
  // where the cask is the style's and the bottle does not state it.
  const usual = own
    ? (cause && ofStyleOnly(cause) && card.styleDrink
      ? { kind: card.styleDrink, from: own }
      : null)
    : card.usualAroma(key);
  const from = own || usual?.from;
  if (!from) return null;
  return {
    name: aromaLabel(key),
    brief: scentPhrase(short(key)),
    whole: true,
    causes: [],
    marks: [],
    lack: false,
    of: { aroma: aromaEffect(key) ?? undefined, side: "high" },
    body: "",
    // 자두 향은 말벡 품종에서 오는 향이에요.
    point: {
      cause: usual && !own ? null : cause,
      open: usual
        // Not 보통 (the user's decision, 2026-11-29): 피어나는 향인 경우가
        // 많아요. 향 stays: 상큼한 경우, 배어든 경우 would say another thing.
        ? {
          taste: `${usual.kind}의 ${aroma}`,
          from: `${from} 향인 경우가 많아요`,
        }
        : { taste: aroma, from: `${from} 향이에요` },
      why: "",
      act: "",
    },
  };
}
