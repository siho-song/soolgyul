/**
 * What the verdict says: a headline, one short sentence addressed by name,
 * and the hashtags: up to three that name what the verdict rests on, then up
 * to three of the bottle's aromas. A dimension is named by where the bottle
 * stands among its own kind ("#묵직한_무게감" is heavy for a red wine, not
 * heavy among all drinks). The hashtags carry the specifics; the sentence
 * says how they relate to the reader's records.
 *
 * A bottle that is not judged gets a headline and a sentence that say why,
 * and no face: its kind is one the reader has no record of, it shares no
 * measured dimension with their records, or it has no data.
 */
import { aromaName } from "../record_reading/dictionary/aromas.ts";
import type {
  AromaFamily,
  PlaceAxis,
} from "../record_reading/facts/kind_place.ts";
import { AROMA_EFFECTS } from "../record_reading/facts/aroma_effects.ts";
import { andJoin, josa } from "../korean.ts";
import type { Reason, TasteFitBadge, Verdict } from "./badge_for_bottle.ts";
import type { FactKind } from "./fit_bottle.ts";

type TasteFitCopy = {
  headline: string;
  tags: readonly string[];
  sentence: string;
};

/** A dimension at the low, middle and high third of the bottle's kind. */
const AXIS_TAGS: Record<PlaceAxis, readonly [string, string, string]> = {
  sweetness: ["#은은한_단맛", "#적당한_단맛", "#또렷한_단맛"],
  acidity: ["#부드러운_산미", "#적당한_산미", "#산뜻한_산미"],
  bitterness: ["#옅은_쌉쌀함", "#적당한_쌉쌀함", "#또렷한_쌉쌀함"],
  astringency: ["#매끈한_질감", "#적당한_떫은맛", "#또렷한_떫은맛"],
  body: ["#가벼운_무게감", "#적당한_무게감", "#묵직한_무게감"],
  carbonation: ["#잔잔한_탄산", "#적당한_탄산", "#톡쏘는_탄산"],
  alcohol: ["#순한_알코올감", "#적당한_알코올감", "#또렷한_알코올감"],
  finish_length: ["#짧은_여운", "#적당한_여운", "#긴_여운"],
  finish_character: ["#깔끔한_끝맛", "#적당한_끝맛", "#진한_끝맛"],
  aroma_intensity: ["#은은한_향", "#적당한_향", "#풍성한_향"],
};

/** The same places said as what the reader minded: too little, or too much. */
const BURDEN_TAGS: Partial<
  Record<PlaceAxis, readonly [string | null, string | null]>
> = {
  sweetness: ["#옅은_단맛", "#진한_단맛"],
  acidity: ["#약한_산미", "#날카로운_산미"],
  bitterness: [null, "#강한_쌉쌀함"],
  astringency: [null, "#강한_떫은맛"],
  carbonation: ["#약한_탄산", "#강한_탄산"],
  alcohol: [null, "#센_알코올감"],
};

const FAMILY_TAGS: Partial<Record<AromaFamily, string>> = {
  effect_fresh_fruit: "#상큼한_과일향",
  effect_sour_fruit: "#새콤한_과일향",
  effect_ripe_fruit: "#농익은_과일향",
  effect_floral: "#꽃향",
  effect_sweet_scent: "#달큰한향",
  effect_wood: "#오크향",
  effect_grain_nut: "#곡물향",
  effect_green: "#허브향",
  effect_roast: "#로스팅향",
  effect_smoke: "#스모키향",
  effect_vegetal: "#채소향",
};

/** 피트 and 스파이시 named by a bottle that carries none of it, in the words of the gauge's lowest step. */
const ABSENT_TAGS: Partial<Record<AromaFamily, string>> = {
  effect_smoke: "#연기향_없는_깔끔함",
  effect_spice: "#향신료향_없는_순함",
};

/** What a shared fact is called after its name: #바롤로_산지, #라프로익_증류소. */
export const FACT_WORDS: Readonly<Record<FactKind, string>> = {
  style: "산지",
  grape: "품종",
  producer: "양조장",
  cask: "숙성",
  grade: "등급",
  ingredient: "원료",
};
/** The maker said as the drink's own: a whisky's distillery, a wine's winery. */
const MAKER_OF_GROUP: Readonly<Record<string, string>> = {
  위스키: "증류소",
  와인: "와이너리",
  "스파클링 와인": "와이너리",
  "주정강화 와인": "와이너리",
  "증류식 소주": "증류소",
};

const LEVEL_INDEX = { low: 0, mid: 1, high: 2 } as const;

/** "네비올로(바롤로·바르바레스코)" and "피노 그리지오·피노 그리" are tagged by their first name. */
const hashtagWord = (name: string) =>
  name.split(/[(·]/)[0].trim().replace(/\s+/g, "_");

function reasonTag(
  reason: Reason,
  badge: TasteFitBadge,
  group: string | null,
): string {
  if ("fact" in reason) {
    const word = reason.fact === "producer"
      ? MAKER_OF_GROUP[group ?? ""] ?? FACT_WORDS.producer
      : FACT_WORDS[reason.fact];
    return `#${hashtagWord(reason.name)}_${word}`;
  }
  if ("family" in reason) {
    const noun = AROMA_EFFECTS[reason.family].noun.replace(/\s+/g, "_");
    return reason.absent
      ? ABSENT_TAGS[reason.family] ?? `#${noun}_없음`
      : FAMILY_TAGS[reason.family] ?? `#${noun}`;
  }
  const minded = badge === "caution" && reason.level !== "mid"
    ? BURDEN_TAGS[reason.axis]?.[reason.level === "low" ? 0 : 1]
    : null;
  return minded ?? AXIS_TAGS[reason.axis][LEVEL_INDEX[reason.level]];
}

/** "#체리향", "#레몬_라임향"; an aroma the dictionary cannot name is left out. */
/** An aroma's hashtag: 향 is added unless the name already ends in a word for a smell. */
export function aromaTag(key: string): string | null {
  const name = aromaName(key);
  if (!name) return null;
  const tag = name.replace(/[·\s]+/g, "_");
  return /(냄새|내|향)$/.test(name) ? `#${tag}` : `#${tag}향`;
}

const HEADLINES: Record<TasteFitBadge, string> = {
  star: "딱 맞는 PICK",
  neutral: "무난한 PICK",
  unfamiliar: "낯선 PICK",
  caution: "아쉬운 PICK",
  no_info: "아직 이 술의 정보가 없어요",
};

/**
 * How the bottle may suit the reader, in the headline's own words, for a
 * page that has no room for the whole verdict (a friend's note). A guess
 * says it as its headline does.
 */
const FIT_WORDS: Record<TasteFitBadge, string | null> = {
  star: "딱 맞을 수 있어요",
  neutral: "무난할 수 있어요",
  unfamiliar: "낯설 수 있어요",
  caution: "아쉬울 수 있어요",
  no_info: null,
};
const GUESS_FIT_WORDS: Record<
  NonNullable<Verdict["guess"]>["side"],
  string
> = {
  near: "잘 맞을 수 있어요",
  plain: "무난할 수 있어요",
  different: "낯설 수 있어요",
  burden: "아쉬울 수 있어요",
};

/** "시호님 입맛에는 잘 맞을 수 있어요"; "내 입맛에는 …" for a reader without a name; null when nothing is known. */
export function fitLine(verdict: Verdict, name: string | null): string | null {
  const words = verdict.guess
    ? GUESS_FIT_WORDS[verdict.guess.side]
    : FIT_WORDS[verdict.badge];
  return words ? `${name ? `${name}님` : "내"} 입맛에는 ${words}` : null;
}

/** "민지님께서 " or, for a reader without a display name, nothing. */
const reader = (name: string | null, suffix: string) =>
  name ? `${name}님${suffix}` : "";

function unjudged(verdict: Verdict): TasteFitCopy {
  switch (verdict.unjudged) {
    case "no_record": {
      const kind = verdict.group ?? "이 종류";
      return {
        headline: `아직 ${kind} 기록이 없어요`,
        tags: [],
        // Said as getting to know the reader, and tied to a day they drink
        // one anyway: the copy never asks anyone to drink this bottle.
        sentence:
          // Said of a kind outside the groups the fit compares: no record
          // of another kind is read for it.
          `아직 마셔본 ${kind} 기록이 없어 다른 술 기록만으로는 추측하기 어려웠어요. ` +
          `${
            josa(`${kind}{을}`)
          } 드신 날 가벼운 메모라도 남겨 주시면, 다음부턴 취향에 맞을지 콕 짚어 드릴게요!`,
      };
    }
    default:
      return {
        headline: HEADLINES.no_info,
        tags: [],
        sentence: "아직 맛 정보가 없는 술이라 취향과 비교하기 어려워요.",
      };
  }
}

/** The likeness verdict compared the bottle with one the reader liked, or it is their own. */
const heldAgainstLiked = (verdict: Verdict) =>
  verdict.likeness?.basis.is === "like" ||
  verdict.likeness?.basis.is === "same";

function sentence(verdict: Verdict, name: string | null): string {
  const kind = verdict.group ?? "술";
  switch (verdict.badge) {
    case "star":
      return `평소 ${
        reader(name, "께서 ")
      }좋아하신 특징들을 갖고 있어서 시도해 보셔도 괜찮아요.`;
    case "caution":
      return `평소 ${
        reader(name, "께서 ")
      }부담을 느끼신 특징들을 갖고 있어서 입에 안 맞을 수 있어요.`;
    case "unfamiliar":
      return josa(
        `평소 ${
          reader(name, "께서 ")
        }좋아하신 ${kind}{과}는 꽤 다른 특징이 있어요. 부담이라고 하신 적은 없는, 아직 기록에 없는 쪽이에요.`,
      );
    default:
      // A bottle held against one the reader liked (likeness/verdict.ts)
      // says the usual line, whether or not a hashtag can name what the two
      // share; the other line is for a bottle held against none of them
      // that has no reason to give.
      if (verdict.likeness?.basis.is === "thin") {
        // Too little is known of it to hold it against any recorded bottle:
        // said as not compared, never as compared and found alike.
        return josa(
          `아직 자료가 적은 술이라 ${
            reader(name, "께서 ")
          }기록하신 ${kind}{과} 비교하기 어려워요.`,
        );
      }
      return verdict.reasons.length > 0 || heldAgainstLiked(verdict)
        ? josa(
          `평소 ${
            reader(name, "께서 ")
          }좋아하신 ${kind}{과} 크게 다르지 않아서, 무난하게 즐기기 좋은 술이에요.`,
        )
        : josa(
          `${
            reader(name, "께서 ")
          }기록하신 ${kind}{과} 견주어 눈에 띄게 다른 점도, 부담이라고 하신 특징도 없는 술이에요.`,
        );
  }
}

/**
 * What a guess says under the face it wears: the headline, which alone tells
 * a guess from a verdict ("… 것 같아요"), and the line that stands in when no
 * reason can be worded.
 */
const GUESS_WORDS: Record<
  NonNullable<Verdict["guess"]>["side"],
  { headline: string; says: string }
> = {
  near: {
    headline: "잘 맞을 것 같아요",
    says: "평소 좋아하시는 스타일과 비슷한 특징을 갖고 있어요.",
  },
  plain: {
    headline: "무난할 것 같아요",
    says: "취향에서 크게 벗어나는 특징은 없어요.",
  },
  different: {
    headline: "낯설 것 같아요",
    says: "평소 좋아하시는 스타일과는 다른 특징을 갖고 있어요.",
  },
  burden: {
    headline: "아쉬울 것 같아요",
    says: "평소 조금 부담스러워하신 특징과 비슷한 면이 있어요.",
  },
};

/** A third of a dimension as said before a noun ("묵직한 편") and before another word ("묵직하고 …"). */
type SideWord = readonly [of: string, and: string];

/** A dimension's low, middle and high third of a kind. */
const AXIS_SIDES: Partial<
  Record<PlaceAxis, readonly [SideWord, SideWord, SideWord]>
> = {
  sweetness: [
    ["단맛이 적은", "단맛이 적고"],
    ["단맛이 적당한", "단맛이 적당하고"],
    ["단맛이 또렷한", "단맛이 또렷하고"],
  ],
  acidity: [
    ["산미가 부드러운", "산미가 부드럽고"],
    ["산미가 적당한", "산미가 적당하고"],
    ["산미가 산뜻한", "산미가 산뜻하고"],
  ],
  bitterness: [
    ["쌉쌀함이 옅은", "쌉쌀함이 옅고"],
    ["쌉쌀함이 적당한", "쌉쌀함이 적당하고"],
    ["쌉쌀함이 또렷한", "쌉쌀함이 또렷하고"],
  ],
  astringency: [
    ["떫은맛이 적은", "떫은맛이 적고"],
    ["떫은맛이 적당한", "떫은맛이 적당하고"],
    ["떫은맛이 또렷한", "떫은맛이 또렷하고"],
  ],
  body: [
    ["가벼운", "가볍고"],
    ["무게감이 적당한", "무게감이 적당하고"],
    ["묵직한", "묵직하고"],
  ],
  carbonation: [
    ["탄산이 잔잔한", "탄산이 잔잔하고"],
    ["탄산이 적당한", "탄산이 적당하고"],
    ["탄산이 톡 쏘는", "탄산이 톡 쏘고"],
  ],
  finish_length: [
    ["여운이 짧은", "여운이 짧고"],
    ["여운이 적당한", "여운이 적당하고"],
    ["여운이 긴", "여운이 길고"],
  ],
};

/** "단맛이 또렷하고 묵직한": every word but the last joined by -고. */
const together = (words: readonly SideWord[]) =>
  words.map((word, index) => index < words.length - 1 ? word[1] : word[0])
    .join(" ");

/** What a bottle of a kind is called for short where its kind was already said: "…매력적인 와인이에요". */
const SHORT_KIND: Readonly<Record<string, string>> = {
  와인: "와인",
  "스파클링 와인": "와인",
  "주정강화 와인": "와인",
  탁주: "탁주",
  과실주: "과실주",
  "증류식 소주": "소주",
  위스키: "위스키",
  사케: "사케",
};
const shortKind = (group: string | null | undefined) =>
  SHORT_KIND[group ?? ""] ?? "술";

/** Aroma names said as "…풍미" when they close a list of two or more ("… 과일 향과 달큰한 풍미"). */
const AS_FLAVOR = new Set([
  "달큰한 향",
  "구수한 향",
  "스모키한 향",
  "묵직한 향",
  "감칠맛 나는 향",
  "크림 같은 향",
]);
function charms(nouns: readonly string[]): string {
  const last = nouns[nouns.length - 1];
  return andJoin(
    nouns.length > 1 && AS_FLAVOR.has(last)
      ? [...nouns.slice(0, -1), last.replace(/ 향$/, " 풍미")]
      : nouns,
  );
}

type AxisReason = Extract<Reason, { axis: PlaceAxis }>;

/** A third the hashtag writes as one word and a sentence does not. */
const TASTE_NOUN_AS_SAID: Readonly<Record<string, string>> = {
  "톡쏘는 탄산": "톡 쏘는 탄산",
};

/** "묵직한 무게감": a dimension's third as the hashtag names it. */
function tasteNoun(reason: AxisReason): string {
  const noun = AXIS_TAGS[reason.axis][LEVEL_INDEX[reason.level]].slice(1)
    .replace(/_/g, " ");
  return TASTE_NOUN_AS_SAID[noun] ?? noun;
}

/**
 * What a guess says, and the reasons it named: the bottle held against the
 * reader's taste, from the reasons of both sides. A taste that only lies
 * near what the reader liked is never named: "가벼운 편" and "묵직한 편"
 * would both be said to a reader who liked the middle.
 *
 * First what the bottle is like, then how that stands to what the reader
 * likes, each sentence ending on what the bottle has ("… 갖추고 있어요").
 * Several tastes are joined by -고.
 */
function becauseOf(
  verdict: Verdict,
  kind: string,
): { said: string[]; named: Reason[] } {
  const { side, liked, likedFrom = {}, other = [] } = verdict.guess!;
  const said: string[] = [];

  if (side === "burden") {
    const named: Reason[] = [];
    const families: string[] = [];
    for (const reason of verdict.reasons) {
      if ("fact" in reason) continue;
      if ("family" in reason) {
        if (reason.absent) continue;
        families.push(AROMA_EFFECTS[reason.family].noun);
        named.push(reason);
        continue;
      }
      const words = AXIS_SIDES[reason.axis];
      if (!words) continue;
      said.push(
        `${kind} 중에서도 ${
          words[LEVEL_INDEX[reason.level]][0]
        } 편이에요. 평소 조금 부담스러워하신 특징을 갖고 있어요.`,
      );
      named.push(reason);
    }
    if (families.length > 0) {
      said.push(
        josa(`평소 조금 부담스러워하신 ${andJoin(families)}{을} 갖고 있어요.`),
      );
    }
    return { said: said.slice(0, 2), named };
  }

  // The bottle's tastes off the reader's side and on it, and its aromas the
  // reader liked or has no record of.
  const off: { reason: AxisReason; bottle: SideWord; mine: SideWord }[] = [];
  const on: { reason: AxisReason; bottle: SideWord }[] = [];
  const likedAromas: { reason: Reason; noun: string }[] = [];
  const newAromas: { reason: Reason; noun: string }[] = [];
  const read = (reasons: readonly Reason[], differs: boolean) => {
    for (const reason of reasons) {
      if ("fact" in reason) continue;
      if ("family" in reason) {
        if (reason.absent) continue;
        (differs ? newAromas : likedAromas).push({
          reason,
          noun: AROMA_EFFECTS[reason.family].noun,
        });
        continue;
      }
      const words = AXIS_SIDES[reason.axis];
      const mine = liked[reason.axis];
      if (!words || !mine) continue;
      const bottle = words[LEVEL_INDEX[reason.level]];
      if (differs) {
        if (mine !== reason.level) {
          off.push({ reason, bottle, mine: words[LEVEL_INDEX[mine]] });
        }
      } else if (mine === reason.level) on.push({ reason, bottle });
    }
  };
  read(verdict.reasons, side === "different");
  read(other, side !== "different");

  const offs = off.slice(0, 2);
  const aromas = likedAromas.map((aroma) => aroma.noun);
  if (offs.length > 0) {
    // "와인과는 다른 결" only when those likes were of wines; else 술.
    const short = shortKind(verdict.group);
    const sameKind = offs.every(({ reason }) => {
      const kinds = likedFrom[reason.axis] ?? [];
      return kinds.length > 0 &&
        kinds.every((name) => shortKind(name) === short);
    });
    const usual = `평소 좋아하시는 ${
      together(offs.map((taste) => taste.mine))
    } ${sameKind ? short : "술"}{과}는`;
    if (aromas.length > 0 || on.length > 0) {
      // Both sides. A liked taste stands beside the differing ones as what
      // the bottle is like; with no liked aroma it is what closes the
      // sentence.
      const ons = on.slice(0, 1);
      const traits = [
        ...offs.map((taste) => taste.bottle),
        ...(aromas.length > 0 ? ons.map((taste) => taste.bottle) : []),
      ];
      said.push(`${kind} 중에서도 ${together(traits)} 편이에요.`);
      said.push(josa(
        aromas.length > 0
          ? `${usual} 다른 결이지만, 좋아하시는 ${
            charms(aromas)
          }{을} 갖추고 있어요.`
          : `${usual} 다르지만, 좋아하시는 ${
            tasteNoun(ons[0].reason)
          }{은} 갖추고 있어요.`,
      ));
      return {
        said,
        named: [
          ...offs.map((taste) => taste.reason),
          ...ons.map((taste) => taste.reason),
          ...likedAromas.map((aroma) => aroma.reason),
        ],
      };
    }
    said.push(
      `${kind} 중에서도 ${
        together(offs.map((taste) => taste.bottle))
      } 편이에요.`,
    );
    said.push(josa(`${usual} 조금 다른 특징을 갖고 있어요.`));
    return { said, named: offs.map((taste) => taste.reason) };
  }
  if (side === "different") {
    // Nothing of a taste to say: an aroma the records do not hold, or the
    // stand-in line.
    if (newAromas.length > 0) {
      said.push(josa(
        `지금까지 드신 기록엔 없던 ${
          andJoin(newAromas.map((aroma) => aroma.noun))
        }{을} 갖고 있어요.`,
      ));
    }
    return { said, named: newAromas.map((aroma) => aroma.reason) };
  }
  const ons = on.slice(0, 2);
  const tastes = together(ons.map((taste) => taste.bottle));
  if (ons.length > 0 && aromas.length > 0) {
    said.push(
      `${kind} 중에서도 평소 좋아하시는 ${tastes} 편이고, 좋아하시는 ${
        andJoin(aromas)
      }도 갖추고 있어요.`,
    );
  } else if (ons.length > 0) {
    said.push(
      `${kind} 중에서도 평소 좋아하시는 ${tastes} 특징을 갖고 있어요.`,
    );
  } else if (aromas.length > 0) {
    said.push(
      josa(`평소 좋아하시는 ${andJoin(aromas)}{을} 갖추고 있어요.`),
    );
  }
  return {
    said,
    named: [
      ...ons.map((taste) => taste.reason),
      ...likedAromas.map((aroma) => aroma.reason),
    ],
  };
}

function guessed(verdict: Verdict): TasteFitCopy {
  const { side } = verdict.guess!;
  const kind = verdict.group ?? "이 종류";
  const words = GUESS_WORDS[side];
  const { said, named } = becauseOf(verdict, kind);
  const reasonTags = [
    ...new Set(
      named.map((r) =>
        reasonTag(r, side === "burden" ? "caution" : "neutral", verdict.group)
      ),
    ),
  ].slice(0, 3);
  const aromaTags = verdict.aromas.flatMap((key) => {
    const tag = aromaTag(key);
    return tag ? [tag] : [];
  }).slice(0, 3);
  return {
    headline: words.headline,
    tags: [...new Set([...reasonTags, ...aromaTags])],
    // No opener: the sentence is the bottle held against the reader's
    // taste, and nothing before it.
    sentence: said.length > 0 ? said.join(" ") : words.says,
  };
}

export function composeCopy(
  verdict: Verdict,
  readerName: string | null,
): TasteFitCopy {
  if (verdict.guess) return guessed(verdict);
  if (verdict.badge === "no_info") return unjudged(verdict);
  const reasonTags = [
    ...new Set(
      verdict.reasons.map((r) => reasonTag(r, verdict.badge, verdict.group)),
    ),
  ].slice(0, 3);
  const aromaTags = verdict.aromas.flatMap((key) => {
    const tag = aromaTag(key);
    return tag ? [tag] : [];
  }).slice(0, 3);
  return {
    headline: HEADLINES[verdict.badge],
    tags: [...new Set([...reasonTags, ...aromaTags])],
    sentence: sentence(verdict, readerName),
  };
}
