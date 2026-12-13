/**
 * What a likeness verdict says: the headline of its face, hashtags that name
 * the facts the bottle is known by, and a sentence that holds the bottle
 * against the member's records by name: which recorded bottle it comes
 * closest to and on what, what puts it outside what they have drunk, or
 * which mark of theirs it carries.
 *
 * Only facts are said (how smoky, which casks, how strong, whose bottle);
 * a likeness score is never shown, and a taste nobody measured is not named.
 */
import { andJoin, josa } from "../../korean.ts";
import type { Verdict } from "../badge_for_bottle.ts";
import { aromaTag, hashtagWord, HEADLINES, reader } from "../copy.ts";
import type { Sheet } from "./sheet.ts";
import type { Compared, LikenessGround } from "./verdict.ts";

type Copy = { headline: string; tags: readonly string[]; sentence: string };

/** The words of one group: its bottles, its maker, and how each item is said. */
type GroupWords = {
  /** "위스키": the member's recorded bottles of the group. */
  bottles: string;
  maker: string;
  /** A frame, where the bottle's kind has no name, and what a member who never drank it is told. */
  frames: Readonly<Record<string, { is: string; neverDrunk: string }>>;
};

const WORDS: Readonly<Record<string, GroupWords>> = {
  whisky: {
    bottles: "위스키",
    maker: "증류소",
    frames: {
      american: {
        is: "미국 위스키",
        neverDrunk: "기록하신 위스키 중에 미국 위스키는 아직 없어요",
      },
      scotch_type: {
        is: "몰트·블렌디드 계열 위스키",
        neverDrunk: "기록하신 위스키는 모두 미국 위스키였어요",
      },
    },
  },
};

const scaleOf = (sheet: Sheet, item: string): number | null => {
  const value = sheet.items[item];
  return value && "scale" in value ? value.scale : null;
};
const setOf = (sheet: Sheet, item: string): readonly string[] => {
  const value = sheet.items[item];
  return value && "set" in value ? value.set : [];
};

/** Hardly any smoke up to here, and plainly smoky from there. */
const NO_SMOKE = 0.7;
const SMOKY = 2.5;

const CASK_WORDS: Readonly<Record<string, { said: string; tag: string }>> = {
  sherry: { said: "셰리 통", tag: "#셰리_캐스크" },
  wine: { said: "와인 통", tag: "#와인_캐스크" },
  bourbon: { said: "버번 통", tag: "#버번_캐스크" },
  new_oak: { said: "새 오크통", tag: "#새_오크통" },
};

/** The hashtags of the bottle's facts: its smoke, its casks, and its maker where the member's bottle shares it. */
function factTags(ground: LikenessGround): string[] {
  const tags: string[] = [];
  const smoke = scaleOf(ground.sheet, "smoke");
  if (smoke !== null && smoke >= SMOKY) tags.push("#스모키향");
  if (smoke !== null && smoke <= NO_SMOKE) tags.push("#연기향_없는_깔끔함");
  for (const cask of setOf(ground.sheet, "cask")) {
    if (CASK_WORDS[cask]) tags.push(CASK_WORDS[cask].tag);
  }
  const { basis } = ground;
  if ("alike" in basis && sameMaker(basis) && ground.producer) {
    tags.unshift(`#${hashtagWord(ground.producer)}_${makerWord(ground)}`);
  }
  return tags.slice(0, 3);
}

/** Whether the two bottles are of one maker (written as `producer` or, for 미국식, `distillery`). */
const sameMaker = (compared: Pick<Compared, "alike">) =>
  compared.alike.includes("producer") || compared.alike.includes("distillery");

/** What the maker of a whisky is called: a blend is a brand's, not a distillery's. */
function makerWord(ground: LikenessGround): string {
  const kind = ground.sheet.items.kind;
  const blended = kind && "name" in kind &&
    (kind.name === "blended_whisky" || kind.name === "blended_malt_whisky");
  return blended ? "브랜드" : WORDS[ground.groupKey].maker;
}

/** How both bottles stand on smoke, where they are alike on it: before a noun, before more ("…고") and at the end. */
function smokeAlike(
  a: Sheet,
  b: Sheet,
): { of: string; and: string; end: string } {
  const one = scaleOf(a, "smoke") ?? 0;
  const other = scaleOf(b, "smoke") ?? 0;
  if (one <= NO_SMOKE && other <= NO_SMOKE) {
    return {
      of: "처럼 스모키하지 않은",
      and: "둘 다 스모키하지 않고",
      end: "둘 다 스모키하지 않아요",
    };
  }
  if (one >= SMOKY && other >= SMOKY) {
    return {
      of: "처럼 스모키한",
      and: "둘 다 스모키하고",
      end: "둘 다 스모키해요",
    };
  }
  return {
    of: "{과} 연기 향의 세기가 비슷한",
    and: "연기 향의 세기가 비슷하고",
    end: "연기 향의 세기가 비슷해요",
  };
}

/** What the two bottles share beyond their maker, as one sentence, or nothing. */
function alikeSentence(compared: Compared, sheet: Sheet): string {
  const alike = (item: string) => compared.alike.includes(item);
  if (alike("smoke")) {
    const { and, end } = smokeAlike(compared.nearestSheet, sheet);
    return alike("cask") ? `${and} 숙성한 통도 비슷해요.` : `${end}.`;
  }
  if (alike("cask")) return "숙성한 통이 비슷해요.";
  if (alike("abv")) return "도수가 비슷해요.";
  if (alike("age")) return "숙성 연수가 비슷해요.";
  return "";
}

/** An item as a sentence names it. A kind that is the same is not worth saying. */
const ITEM_SAID: Readonly<Record<string, string>> = {
  smoke: "연기 향의 세기",
  cask: "숙성한 통",
  abv: "도수",
  age: "숙성 연수",
  kind: "종류",
  grain: "종류",
};
const saidOf = (items: readonly string[]) =>
  items.flatMap((item) => ITEM_SAID[item] ?? []);

/** What the asked bottle is like next to the nearest one: "…처럼 스모키하지 않은", "…과 숙성한 통이 비슷한". */
function alikeOf(compared: Compared, sheet: Sheet): string | null {
  if (compared.alike.includes("smoke")) {
    return smokeAlike(compared.nearestSheet, sheet).of;
  }
  const item = saidOf(
    compared.alike.filter((i) => i !== "kind" && i !== "grain"),
  )[0];
  return item ? `{과} ${item}{이} 비슷한` : null;
}

function likeSentence(
  verdict: Verdict,
  compared: Compared,
  ground: LikenessGround,
  who: string,
): string {
  const nearest = compared.nearest;
  if (verdict.badge === "star") {
    const first = sameMaker(compared)
      ? `${who}기록하신 ${nearest}{과} 같은 ${makerWord(ground)}의 술이에요.`
      : `${who}기록하신 ${nearest}{과} 많이 닮은 술이에요.`;
    return josa(
      [first, alikeSentence(compared, ground.sheet)].filter(Boolean).join(" "),
    );
  }
  const alike = alikeOf(compared, ground.sheet);
  const unlike = saidOf(compared.unlike).slice(0, 2);
  const differs = unlike.length > 0 ? ` ${andJoin(unlike)}{은} 달라요.` : "";
  if (alike) {
    return josa(`${who}기록하신 ${nearest}${alike} 술이에요.${differs}`);
  }
  return josa(
    unlike.length > 0
      ? `${who}기록하신 ${nearest}{과} 견주면 ${andJoin(unlike)}{이} 달라요.`
      : `${who}기록하신 ${nearest}{과} 견주어 크게 닮지도 다르지도 않은 술이에요.`,
  );
}

/** The bottles the member has tried, by the most smoke among them. */
function triedSmoke(ground: LikenessGround): string {
  const high = ground.tried.scales.smoke?.high ?? 0;
  return high <= NO_SMOKE
    ? "스모키하지 않은"
    : high < SMOKY
    ? "스모키하지 않거나 연기 향이 약한"
    : "연기 향이 이보다 약한";
}

function sentence(verdict: Verdict, ground: LikenessGround, who: string) {
  const { basis, sheet } = ground;
  const words = WORDS[ground.groupKey];
  switch (basis.is) {
    case "same":
      return basis.again
        ? `${who}또 마시고 싶다고 기록하신 바로 그 술이에요.`
        : `${who}기록하신 바로 그 술이에요.`;
    case "like":
      return likeSentence(verdict, basis, ground, who);
    case "thin":
      return `이 술은 알려진 정보가 적어서, ${who}기록하신 ${words.bottles}와 얼마나 닮았는지 가리기 어려웠어요.`;
    case "none_liked":
      return josa(
        `${who}기록하신 ${words.bottles}{은} 모두 다시 마시고 싶지 않다고 하신 술이어서, 이 술이 맞을지 가리기 어려웠어요.`,
      );
    case "frame": {
      const frame = words.frames[sheet.frame];
      return josa(
        `${ground.kind ?? frame?.is ?? words.bottles}{예요}. ${who}${
          frame?.neverDrunk ?? `기록하신 ${words.bottles}와는 다른 종류예요`
        }.`,
      );
    }
    case "beyond": {
      const smoke = scaleOf(sheet, "smoke") ?? 0;
      if (basis.side === "above") {
        return josa(
          `연기 향이 ${
            smoke >= SMOKY ? "강한" : "있는"
          } 술이에요. ${who}기록하신 ${words.bottles}{은} ${
            triedSmoke(ground)
          } 술이었어요.`,
        );
      }
      return josa(
        `${
          smoke <= NO_SMOKE ? "스모키하지 않은" : "연기 향이 약한"
        } 술이에요. ${who}기록하신 ${words.bottles}{은} 모두 연기 향이 ${
          (ground.tried.scales.smoke?.low ?? 0) >= SMOKY ? "강한" : "있는"
        } 술이었어요.`,
      );
    }
    case "far": {
      const unlike = saidOf(basis.unlike).slice(0, 2);
      return josa(
        unlike.length > 0
          ? `${who}기록하신 ${words.bottles}들과는 ${
            andJoin(unlike)
          }{이} 많이 다른 술이에요.`
          : `${who}기록하신 ${words.bottles}들과는 만든 방식이 많이 다른 술이에요.`,
      );
    }
    case "minded_bottle":
      return basis.very
        ? `${who}다시 마시고 싶지 않다고 기록하신 바로 그 술이에요.`
        : josa(
          `${who}다시 마시고 싶지 않다고 하신 ${basis.name}{과} 많이 닮은 술이에요.`,
        );
    case "minded":
      return basis.side === "low"
        ? josa(
          `${basis.from}{은} 연기 향이 약해서 아쉽다고 하셨는데, 이 술도 연기 향이 약해요.`,
        )
        : basis.side === "high"
        ? `${basis.from}의 연기 향을 아쉬워하셨는데, 이 술도 그만큼 스모키해요.`
        : `${basis.from}의 연기 향을 아쉬워하셨는데, 이 술도 연기 향이 비슷해요.`;
  }
}

export function composeLikenessCopy(
  verdict: Verdict,
  readerName: string | null,
): Copy {
  const ground = verdict.likeness!;
  const aromaTags = verdict.aromas.flatMap((key) => aromaTag(key) ?? []);
  return {
    headline: HEADLINES[verdict.badge],
    tags: [...new Set([...factTags(ground), ...aromaTags.slice(0, 3)])],
    sentence: sentence(verdict, ground, reader(readerName, "께서 ")),
  };
}
