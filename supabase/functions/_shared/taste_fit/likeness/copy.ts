/**
 * What a likeness verdict says: the headline of its face, hashtags that name
 * the facts the bottle is known by, and one sentence that holds the bottle
 * against the member's records by name: which recorded bottle it comes
 * closest to, what puts it outside what they have drunk, or which mark of
 * theirs it carries.
 *
 * The sentence is one flow. What the two bottles share is said as what both
 * are ("…처럼 스모키하지 않은 술"), and what differs is said of the asked
 * bottle with its direction ("도수가 더 높아요"), never as a bare "달라요".
 * So a 딱 맞음 reads as what is shared, and a 무난 as what is shared and
 * then what is not.
 *
 * Only facts are said (how smoky, which casks, how strong, whose bottle);
 * a likeness score is never shown, and a taste nobody measured is not named.
 */
import { andJoin, josa } from "../../korean.ts";
import type { Verdict } from "../badge_for_bottle.ts";
import { aromaTag, hashtagWord, HEADLINES, reader } from "../copy.ts";
import { SURE } from "./numbers.ts";
import type { Sheet } from "./sheet.ts";
import type { Compared, LikenessGround } from "./verdict.ts";
import { AMERICAN } from "./whisky_sheet.ts";

type Copy = { headline: string; tags: readonly string[]; sentence: string };

/** The words of one group: its bottles, its maker, and how each item is said. */
type GroupWords = {
  /** "위스키": the member's recorded bottles of the group. */
  bottles: string;
  maker: string;
  /** A frame, where the bottle's kind has no name, and what a member who never drank it has recorded. */
  frames: Readonly<Record<string, { is: string; neverDrunk: string }>>;
};

const WORDS: Readonly<Record<string, GroupWords>> = {
  whisky: {
    bottles: "위스키",
    maker: "증류소",
    frames: {
      american: {
        is: "미국 위스키",
        neverDrunk: "기록하신 위스키 중에 미국 위스키는 아직 없는데",
      },
      scotch_type: {
        is: "몰트·블렌디드 계열 위스키",
        neverDrunk: "기록하신 위스키는 모두 미국 위스키였는데",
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
const sureOf = (sheet: Sheet, item: string): number =>
  sheet.items[item]?.sure ?? 0;
const nameOf = (sheet: Sheet, item: string): string | null => {
  const value = sheet.items[item];
  return value && "name" in value ? value.name : null;
};

/** Hardly any smoke up to here, and plainly smoky from there. */
const NO_SMOKE = 0.7;
const SMOKY = 2.5;
/**
 * A house that does not peat (or none known to) and no taster's note of
 * smoke: the hashtag says so only up to here. A bottle of a house that
 * peats lightly is not called clean of smoke for its notes not naming it.
 */
const CLEAN = 0.3;

const CASK_WORDS: Readonly<Record<string, { said: string; tag: string }>> = {
  sherry: { said: "셰리 통", tag: "#셰리_캐스크" },
  wine: { said: "와인 통", tag: "#와인_캐스크" },
  bourbon: { said: "버번 통", tag: "#버번_캐스크" },
  new_oak: { said: "새 오크통", tag: "#새_오크통" },
};

const RECIPE_TAGS: Readonly<Record<string, string>> = {
  wheated: "#밀을_넣은_버번",
  high_rye: "#호밀이_많은_버번",
};

/** The hashtags of the bottle's facts: its maker where the member's bottle shares it, its smoke, grain recipe and casks. */
function factTags(ground: LikenessGround): string[] {
  const tags: string[] = [];
  const american = ground.sheet.frame === AMERICAN;
  const smoke = scaleOf(ground.sheet, "smoke");
  if (smoke !== null && smoke >= SMOKY) tags.push("#스모키향");
  // Said of a malt or a blend, where it tells one bottle from another.
  if (smoke !== null && smoke <= CLEAN && !american) {
    tags.push("#연기향_없는_깔끔함");
  }
  const recipe = RECIPE_TAGS[nameOf(ground.sheet, "recipe") ?? ""];
  if (recipe) tags.push(recipe);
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
  const kind = nameOf(ground.sheet, "kind");
  const blended = kind === "blended_whisky" || kind === "blended_malt_whisky";
  return blended ? "브랜드" : WORDS[ground.groupKey].maker;
}

/**
 * A fact as it is said before a noun ("스모키하지 않은"), before more
 * ("스모키하지 않고") and closing the sentence ("스모키하지 않아요").
 */
type Said = { of: string; and: string; end: string };
const said = (of: string, and: string, end: string): Said => ({
  of,
  and,
  end,
});

/** "스모키하지 않고 버번 통에서 숙성한": every fact but the last before more, the last as asked. */
const together = (facts: readonly Said[], last: "of" | "end") =>
  facts.map((fact, index) => index < facts.length - 1 ? fact.and : fact[last])
    .join(" ");

const band = (smoke: number) =>
  smoke <= NO_SMOKE ? "none" : smoke >= SMOKY ? "smoky" : "touch";

const NOT_SMOKY = said(
  "스모키하지 않은",
  "스모키하지 않고",
  "스모키하지 않아요",
);
/** Between none and plainly smoky: a touch, or from a peated malt on, plainly there. */
const someSmoke = (smoke: number) =>
  smoke >= 2
    ? said("연기 향이 있는", "연기 향이 있고", "연기 향이 있어요")
    : said(
      "연기 향이 살짝 있는",
      "연기 향이 살짝 있고",
      "연기 향이 살짝 있어요",
    );

/** How smoky both bottles are, where they stand in one band. */
function smokeShared(liked: number, asked: number): Said | null {
  if (band(liked) !== band(asked)) return null;
  switch (band(asked)) {
    case "none":
      return NOT_SMOKY;
    case "smoky":
      return said("스모키한", "스모키하고", "스모키해요");
    default:
      // Said by the fainter of the two, so neither is overstated.
      return someSmoke(Math.min(liked, asked));
  }
}

/** How smoky the asked bottle is next to a liked one of another band. */
function smokeDiffers(liked: number, asked: number): Said | null {
  if (band(liked) === band(asked)) return null;
  switch (band(asked)) {
    case "none":
      return NOT_SMOKY;
    case "smoky":
      return band(liked) === "none"
        ? said("연기 향이 강한", "연기 향이 강하고", "연기 향이 강해요")
        : moreOrLessSmoke(1);
    default:
      return band(liked) === "none" ? someSmoke(asked) : moreOrLessSmoke(-1);
  }
}

const moreOrLessSmoke = (gap: number): Said =>
  gap > 0
    ? said("연기 향이 더 강한", "연기 향이 더 강하고", "연기 향이 더 강해요")
    : said("연기 향이 더 약한", "연기 향이 더 약하고", "연기 향이 더 약해요");

/** "와인 통에서도 숙성한": a cask beside the ones both bottles share. */
const alsoAgedIn = (casks: readonly string[]): Said => {
  const names = andJoin(casks.slice(0, 2).map((cask) => CASK_WORDS[cask].said));
  return said(
    `${names}에서도 숙성한`,
    `${names}에서도 숙성했고`,
    `${names}에서도 숙성했어요`,
  );
};

const agedIn = (casks: readonly string[]): Said => {
  const names = andJoin(casks.slice(0, 2).map((cask) => CASK_WORDS[cask].said));
  return said(
    `${names}에서 숙성한`,
    `${names}에서 숙성했고`,
    `${names}에서 숙성했어요`,
  );
};

/** What stands beside the corn of a bourbon, as both bottles have it. */
const RECIPE_SHARED: Readonly<Record<string, Said>> = {
  wheated: said(
    "호밀 대신 밀을 넣은",
    "호밀 대신 밀을 넣었고",
    "호밀 대신 밀을 넣었어요",
  ),
  high_rye: said(
    "호밀을 많이 넣은",
    "호밀을 많이 넣었고",
    "호밀을 많이 넣었어요",
  ),
  traditional: said(
    "호밀을 조금 넣은",
    "호밀을 조금 넣었고",
    "호밀을 조금 넣었어요",
  ),
};

/** The same of the asked bottle, next to a liked one of another recipe. */
function recipeDiffers(liked: string, asked: string): Said | null {
  if (asked === "wheated") return RECIPE_SHARED.wheated;
  if (asked === "high_rye") {
    return said(
      "호밀을 더 많이 넣은",
      "호밀을 더 많이 넣었고",
      "호밀을 더 많이 넣었어요",
    );
  }
  if (asked !== "traditional") return null;
  return liked === "wheated"
    ? said(
      "밀 대신 호밀을 넣은",
      "밀 대신 호밀을 넣었고",
      "밀 대신 호밀을 넣었어요",
    )
    : said("호밀을 덜 넣은", "호밀을 덜 넣었고", "호밀을 덜 넣었어요");
}

/** A gap this wide in strength (도) or in age (년) is said as 훨씬. */
const MUCH = 12;

/** How much more or less: "더", "훨씬", or "조금 더" where the two are not far apart. */
const degree = (gap: number, apart: boolean) =>
  Math.abs(gap) >= MUCH ? "훨씬" : apart ? "더" : "조금 더";

function strengthDiffers(gap: number, apart: boolean): Said {
  const much = degree(gap, apart);
  return gap > 0
    ? said(
      `도수가 ${much} 높은`,
      `도수가 ${much} 높고`,
      `도수가 ${much} 높아요`,
    )
    : said(
      `도수가 ${much} 낮은`,
      `도수가 ${much} 낮고`,
      `도수가 ${much} 낮아요`,
    );
}

function ageDiffers(gap: number, apart: boolean): Said {
  const much = degree(gap, apart);
  return gap > 0
    ? said(
      `${much} 오래 숙성한`,
      `${much} 오래 숙성했고`,
      `${much} 오래 숙성했어요`,
    )
    : said(
      `숙성 기간이 ${much} 짧은`,
      `숙성 기간이 ${much} 짧고`,
      `숙성 기간이 ${much} 짧아요`,
    );
}

/**
 * The asked bottle held against the liked one it comes closest to: what
 * both are, what they are close on, and what the asked one is that the
 * liked one is not, heaviest first.
 */
type Held = {
  /** What both bottles are: how smoky, which grain recipe, which casks. */
  shared: Said[];
  /** The items the two are close on that only a comparison can say: 도수, 숙성 연수. */
  close: string[];
  /** What the asked bottle is next to the liked one. */
  differs: Said[];
  /** "술", or the kind both bottles are of where that tells something. */
  noun: string;
  /** The asked bottle's kind, where the liked one is of another. */
  otherKind: string | null;
  /** That other kind is far from the liked bottle's (a rye beside a bourbon). */
  kindApart: boolean;
};

function hold(compared: Compared, ground: LikenessGround): Held {
  const liked = compared.nearestSheet;
  const asked = ground.sheet;
  const american = asked.frame === AMERICAN;
  const alike = (item: string) => compared.alike.includes(item);
  const apart = (item: string) => compared.unlike.includes(item);
  const shared: Said[] = [];
  const close: string[] = [];
  const differs: Said[] = [];
  const middling: Said[] = [];

  const recipes = [nameOf(liked, "recipe"), nameOf(asked, "recipe")];
  if (recipes[0] && recipes[1]) {
    if (recipes[0] === recipes[1]) {
      shared.push(RECIPE_SHARED[recipes[0]]);
    } else {
      const differing = recipeDiffers(recipes[0], recipes[1]);
      if (differing) differs.push(differing);
    }
  }

  const smokes = [scaleOf(liked, "smoke"), scaleOf(asked, "smoke")];
  // No American whiskey is peated unless it says so: not worth saying of two.
  if (smokes[0] !== null && smokes[1] !== null) {
    const both = smokeShared(smokes[0], smokes[1]);
    if (both && !(american && band(smokes[1]) === "none")) shared.push(both);
    const differing = smokeDiffers(smokes[0], smokes[1]) ??
      // Both smoky, and one plainly more so (탈리스커 beside 라프로익).
      // Which one is said only where both places were read for the bottle:
      // a house that makes both gives its peated bottles one middle place.
      (apart("smoke")
        ? Math.min(sureOf(liked, "smoke"), sureOf(asked, "smoke")) >= SURE.rule
          ? moreOrLessSmoke(smokes[1] - smokes[0])
          : said(
            "연기 향의 세기가 다른",
            "연기 향의 세기가 다르고",
            "연기 향의 세기가 달라요",
          )
        : null);
    if (differing) differs.push(differing);
  }

  const casks = [setOf(liked, "cask"), setOf(asked, "cask")];
  // Every bourbon ages in new oak, so only another cask is worth naming.
  const worthNaming = (cask: string) =>
    CASK_WORDS[cask] && !(american && cask === "new_oak");
  if (casks[0].length > 0 && casks[1].length > 0) {
    const both = casks[1].filter((cask) => casks[0].includes(cask));
    const named = casks[1].filter(worthNaming);
    if (alike("cask")) {
      const bothNamed = both.filter(worthNaming);
      if (bothNamed.length > 0) shared.push(agedIn(bothNamed));
    } else if (both.length === 0 && named.length > 0) {
      // No cask in common: the asked bottle's own casks say the difference.
      (apart("cask") ? differs : middling).push(agedIn(named));
    } else if (american && named.some((cask) => !both.includes(cask))) {
      // An American whiskey's finishing cask is always on its label, so one
      // beside the new oak both aged in is the asked bottle's own.
      (apart("cask") ? differs : middling).push(
        alsoAgedIn(named.filter((cask) => !both.includes(cask))),
      );
    } else if (apart("cask")) {
      differs.push(
        said("숙성한 통이 다른", "숙성한 통이 다르고", "숙성한 통이 달라요"),
      );
    } else {
      // Some casks in common. Of a malt, a cask the catalog does not list
      // is unknown, not absent, so which one differs is not said.
      middling.push(
        said(
          "숙성한 통이 조금 다른",
          "숙성한 통이 조금 다르고",
          "숙성한 통이 조금 달라요",
        ),
      );
    }
  }

  const scales: [string, string, (gap: number, apart: boolean) => Said][] = [
    ["abv", "도수", strengthDiffers],
    ["age", "숙성 연수", ageDiffers],
  ];
  for (const [item, word, differing] of scales) {
    const one = scaleOf(liked, item);
    const other = scaleOf(asked, item);
    if (one === null || other === null) continue;
    if (alike(item)) close.push(word);
    else {
      (apart(item) ? differs : middling).push(
        differing(other - one, apart(item)),
      );
    }
  }

  // An American whiskey's kind is its grain, so two of one kind are said by
  // it ("…처럼 호밀을 조금 넣은 버번 위스키"). A bottle of another kind than
  // the liked one is never said so after 처럼, which would call the liked
  // bottle that kind too.
  const item = american ? "grain" : "kind";
  const sameKind = nameOf(liked, item) !== null &&
    nameOf(liked, item) === nameOf(asked, item);
  return {
    shared,
    close,
    differs: [...differs, ...middling],
    noun: american && sameKind && ground.kind ? ground.kind : "술",
    otherKind: sameKind ? null : ground.kind,
    kindApart: apart(item),
  };
}

/** 딱 맞음: the liked bottle by name, and what the two share. */
function starSentence(
  compared: Compared,
  ground: LikenessGround,
  who: string,
): string {
  const { shared, close, noun } = hold(compared, ground);
  const nearest = compared.nearest;
  const closeToo = close.length > 0 ? `${andJoin(close)}도 비슷해` : "";
  if (sameMaker(compared)) {
    const first = `${who}기록하신 ${nearest}{과} 같은 ${
      makerWord(ground)
    }의 ${noun}`;
    if (shared.length > 0) {
      return josa(
        `${first}{으로}, 마찬가지로 ${together(shared.slice(0, 2), "end")}.`,
      );
    }
    return josa(
      closeToo
        ? `${first}{으로}, ${closeToo}요.`
        : `${first}{이라} 많이 닮았어요.`,
    );
  }
  if (shared.length > 1 || (shared.length === 1 && !closeToo)) {
    return josa(
      `${who}기록하신 ${nearest}처럼 ${
        together(shared.slice(0, 2), "of")
      } ${noun}{이라} 많이 닮았어요.`,
    );
  }
  if (shared.length === 1) {
    return josa(
      `${who}기록하신 ${nearest}처럼 ${
        shared[0].of
      } ${noun}{이고}, ${closeToo}서 많이 닮았어요.`,
    );
  }
  return josa(
    close.length > 0
      ? `${who}기록하신 ${nearest}{과} ${
        andJoin(close)
      }{이} 비슷한, 많이 닮은 ${noun}{예요}.`
      : `${who}기록하신 ${nearest}{과} 많이 닮은 ${noun}{예요}.`,
  );
}

/** 무난: what the bottle shares with the nearest liked one, then what it is that the liked one is not. */
function plainSentence(
  compared: Compared,
  ground: LikenessGround,
  who: string,
): string {
  const { shared, differs, noun, otherKind, kindApart } = hold(
    compared,
    ground,
  );
  const nearest = compared.nearest;
  const lead = sameMaker(compared)
    ? `${nearest}{과} 같은 ${makerWord(ground)}의 ${noun}`
    : shared.length > 0
    ? (told: number) =>
      `${nearest}처럼 ${
        together(shared.slice(0, told > 1 ? 1 : 2), "of")
      } ${noun}`
    : null;
  if (lead) {
    // Another kind differs too: first where it is far from the liked
    // bottle's (a rye beside a bourbon), last where it is near (a blend
    // beside a malt).
    const ofKind = otherKind
      ? [said(
        `${otherKind}인`,
        josa(`${otherKind}{이고}`),
        josa(`${otherKind}{예요}`),
      )]
      : [];
    const told = (kindApart ? [...ofKind, ...differs] : [...differs, ...ofKind])
      .slice(0, 2);
    const led = typeof lead === "string" ? lead : lead(told.length);
    return josa(
      told.length > 0
        ? `${who}기록하신 ${led}{이지만}, ${together(told, "end")}.`
        : `${who}기록하신 ${led}{예요}.`,
    );
  }
  // Nothing shared worth saying: the bottle is only compared, and called by its own kind.
  const told = differs.slice(0, 2);
  const called = otherKind ?? noun;
  if (told.length > 0) {
    return josa(
      `${who}기록하신 ${nearest}{과} 견주면 ${
        together(told, "of")
      } ${called}{예요}.`,
    );
  }
  return josa(
    otherKind && kindApart
      ? `${who}기록하신 ${nearest}{과}는 종류가 다른 ${otherKind}{예요}.`
      : `${who}기록하신 ${nearest}{과} 견주어 크게 닮지도 다르지도 않은 ${called}{예요}.`,
  );
}

/** An item as a sentence names it. A kind that is the same is not worth saying. */
const ITEM_SAID: Readonly<Record<string, string>> = {
  smoke: "연기 향의 세기",
  cask: "숙성한 통",
  abv: "도수",
  age: "숙성 연수",
  kind: "종류",
  grain: "종류",
  recipe: "곡물 배합",
};
const saidOf = (items: readonly string[]) => [
  ...new Set(items.flatMap((item) => ITEM_SAID[item] ?? [])),
];

/** The bottles the member has tried, by the most smoke among them. */
function triedSmoke(ground: LikenessGround): string {
  const high = ground.tried.scales.smoke?.high ?? 0;
  return high <= NO_SMOKE
    ? "스모키하지 않은"
    : "스모키하지 않거나 연기 향이 약한";
}

function sentence(verdict: Verdict, ground: LikenessGround, who: string) {
  const { basis, sheet } = ground;
  const words = WORDS[ground.groupKey];
  switch (basis.is) {
    case "same":
      return basis.revisit === "want_again"
        ? `${who}또 마시고 싶다고 기록하신 바로 그 술이에요.`
        : basis.revisit === "would_accept_again"
        ? `${who}무난하게 괜찮았다고 기록하신 바로 그 술이에요.`
        : `${who}기록하신 바로 그 술이에요.`;
    case "like":
      return verdict.badge === "star"
        ? starSentence(basis, ground, who)
        : plainSentence(basis, ground, who);
    case "thin":
      return basis.of === "recorded"
        ? josa(
          `${who}기록하신 ${words.bottles}{은} 알려진 정보가 적어서, 이 술과 얼마나 닮았는지 가리기 어려웠어요.`,
        )
        : `이 술은 알려진 정보가 적어서, ${who}기록하신 ${words.bottles}와 얼마나 닮았는지 가리기 어려웠어요.`;
    case "none_liked":
      return josa(
        `${who}기록하신 ${words.bottles}{은} 모두 다시 마시고 싶지 않다고 하신 술이어서, 이 술이 맞을지 가리기 어려웠어요.`,
      );
    case "frame": {
      const frame = words.frames[sheet.frame];
      return josa(
        `${who}${
          frame?.neverDrunk ?? `기록하신 ${words.bottles}와는 종류가 다른데`
        }, 이 술은 ${ground.kind ?? frame?.is ?? words.bottles}{예요}.`,
      );
    }
    case "beyond": {
      const smoke = scaleOf(sheet, "smoke") ?? 0;
      if (basis.side === "above") {
        // The member has had smoky bottles, and this one is far smokier still.
        if ((ground.tried.scales.smoke?.high ?? 0) >= SMOKY) {
          return josa(
            `${who}기록하신 ${words.bottles}보다 연기 향이 훨씬 강한 술이에요.`,
          );
        }
        return josa(
          `${who}기록하신 ${words.bottles}{은} ${
            triedSmoke(ground)
          } 술이었는데, 이 술은 연기 향이 ${
            smoke >= SMOKY ? "강해요" : "있어요"
          }.`,
        );
      }
      return josa(
        `${who}기록하신 ${words.bottles}{은} 모두 연기 향이 ${
          (ground.tried.scales.smoke?.low ?? 0) >= SMOKY ? "강한" : "있는"
        } 술이었는데, 이 술은 ${
          smoke <= NO_SMOKE ? "스모키하지 않아요" : "연기 향이 약해요"
        }.`,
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
