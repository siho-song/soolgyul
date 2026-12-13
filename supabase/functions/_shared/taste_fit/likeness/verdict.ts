/**
 * The likeness verdict: a bottle held against a member's taste in its group
 * (member_taste.ts). The questions are asked in this order, and the first
 * that answers gives the face:
 *
 *   0. the very bottle the member recorded: what they said of it stands.
 *      꼭 다시 마시고 싶어요 → 딱 맞음, 다시 마시지 않겠다 → 아쉬운,
 *      무난하게 괜찮았어요 → 무난, however like another bottle it is
 *   1. something the member marked is in this bottle: it is very like a
 *      bottle they would not have again, or it carries what they called
 *      아쉬웠어요 on a bottle                                    → 아쉬운
 *   2. it lies outside what the member has tried on a dividing item: a
 *      frame they never drank, a place on a dividing scale far beyond
 *      their range                                             → 낯선
 *   3. the member took no bottle of the group well             → 무난
 *   4. it is very like a bottle they liked: over that bottle's own line,
 *      which asks for more where many bottles are as near (line.ts)
 *                                                              → 딱 맞음
 *   5. too little is known to compare it with any liked bottle → 무난
 *   6. it is far from every bottle they have recorded          → 낯선
 *   7. otherwise                                               → 무난
 *
 * A bottle is compared only with the liked bottles enough is known of on
 * both sides: a record nothing much is written of scores full on the little
 * it states, and must neither hide a match with another record nor be named
 * as the nearest.
 *
 * 아쉬운 comes only from what the member marked, never from a taste they
 * have not drunk; 낯선 says "not met yet", never "disliked". A bottle whose
 * dividing item is unknown is never 딱 맞음: a malt whose smoke nobody
 * wrote down may be a peated one.
 *
 * A dividing item makes a bottle 낯선 in 2 alone. 6 reads what kind of
 * bottle the other items make it (its maker aside), against every recorded
 * bottle whether or not it was liked: how much a bottle was wanted again
 * decides 딱 맞음, not whether its like has been met.
 */
import {
  kindByKey,
  producerByKey,
} from "../../record_reading/dictionary/dictionary.ts";
import type { TasteFitBadge } from "../../contract/api.g.ts";
import type { Revisit } from "../../record_reading/answers.ts";
import type { Verdict } from "../badge_for_bottle.ts";
import type { FitBottle } from "../fit_bottle.ts";
import {
  type LikedBottle,
  type MemberTaste,
  mindedCovers,
  type MindedSide,
  type Strand,
  type Tried,
} from "./member_taste.ts";
import { starLine } from "./line.ts";
import { type Likeness, likeness, type Sheet } from "./sheet.ts";

/** The liked bottle the asked one comes closest to, and what the two share. */
export type Compared = {
  nearest: string;
  /** The nearest bottle's sheet, so a sentence can say what both are like. */
  nearestSheet: Sheet;
  /** How many liked bottles its strand holds. */
  strand: number;
  /** The items the two are alike on, and those they differ on, heaviest first. */
  alike: readonly string[];
  unlike: readonly string[];
};

export type Basis =
  /** The very bottle the member recorded and took well, with what they answered of having it again. */
  | { is: "same"; revisit: Revisit }
  | ({ is: "like" } & Compared)
  /** Too little is known to compare: of the asked bottle, or of the bottles the member recorded. */
  | { is: "thin"; of: "asked" | "recorded" }
  /** The member recorded bottles of the group and took none of them well. */
  | { is: "none_liked" }
  | { is: "frame" }
  | { is: "beyond"; item: string; side: "above" | "below" }
  | ({ is: "far" } & Compared)
  | { is: "minded_bottle"; name: string; very: boolean }
  | { is: "minded"; item: string; side: MindedSide; from: string };

/** What the likeness verdict rests on, as its copy reads it. */
export type LikenessGround = {
  /** The group's key (whisky), which the words are chosen by. */
  groupKey: string;
  basis: Basis;
  /** The asked bottle's sheet, its maker's name and its kind's name. */
  sheet: Sheet;
  producer: string | null;
  kind: string | null;
  tried: Tried;
};

/** A list's order reads closeness in hundredths over a few units (service.ts). */
const CLOSENESS_SPAN = 4;

const scaleOf = (sheet: Sheet, item: string): number | null => {
  const value = sheet.items[item];
  return value && "scale" in value ? value.scale : null;
};

type Best = {
  bottle: LikedBottle;
  strand: Strand;
  like: Likeness;
  /** The score, lowered by how much the liked bottle was wanted again. */
  effective: number;
};

export function likenessVerdict(
  bottle: FitBottle,
  taste: MemberTaste,
): Verdict {
  const { reader, group, tried } = taste;
  const { numbers } = reader;
  const sheet = reader.sheet(bottle);

  /** Both bottles state every dividing item: without it nothing strong is said. */
  const dividingKnown = (other: Sheet) =>
    reader.dividing.every((item) => sheet.items[item] && other.items[item]);
  const { from, sure } = numbers.lines.star;

  // Among the liked bottles enough is known of to compare: the one it comes
  // closest to, and the closest whose own line it is over.
  let best: Best | null = null;
  let match: Best | null = null;
  for (const strand of taste.strands) {
    for (const liked of strand.bottles) {
      const like = likeness(liked.sheet, sheet, numbers, strand.weights);
      if (like.known < numbers.minKnown) continue;
      const effective = like.score * liked.wanted;
      const found = { bottle: liked, strand, like, effective };
      if (!best || effective > best.effective) best = found;
      if (
        effective >= from && (!match || effective > match.effective) &&
        dividingKnown(liked.sheet) &&
        (effective >= sure || effective >= starLine(liked.sheet, reader))
      ) {
        match = found;
      }
    }
  }
  const compared = (
    found: { name: string; sheet: Sheet; strand: number; like: Likeness },
  ): Compared => {
    const weighed = found.like.parts.filter((p) => p.weight > 0);
    return {
      nearest: found.name,
      nearestSheet: found.sheet,
      strand: found.strand,
      alike: weighed.filter((p) => p.closeness >= numbers.said.alike)
        .map((p) => p.item),
      unlike: weighed.filter((p) => p.closeness <= numbers.said.unlike)
        .map((p) => p.item),
    };
  };
  const comparedBest = (found: Best): Compared =>
    compared({
      name: found.bottle.name,
      sheet: found.bottle.sheet,
      strand: found.strand.bottles.length,
      like: found.like,
    });
  const tags = [...new Set(bottle.tags.map((tag) => tag.key))];
  const verdict = (badge: TasteFitBadge, basis: Basis): Verdict => ({
    badge,
    group: group.name,
    reasons: [],
    aromas: tags.slice(0, 3),
    closeness: (best?.effective ?? 0) * CLOSENESS_SPAN,
    likeness: {
      groupKey: group.key,
      basis,
      sheet,
      producer: producerByKey(bottle.producer_key)?.names.ko ??
        bottle.producer,
      kind: kindByKey(bottle.style_key)?.names.ko ?? null,
      tried,
    },
  });
  // 0. The very bottle the member recorded: what they said of it stands,
  // however like or unlike another bottle of theirs it is. Recorded more
  // than once, wanting it again speaks first, then not wanting it.
  const own = taste.liked.filter((liked) => liked.name === bottle.name);
  if (own.some((liked) => liked.revisit === "want_again")) {
    return verdict("star", { is: "same", revisit: "want_again" });
  }
  if (
    taste.minded.some((minded) =>
      "bottle" in minded && minded.bottle === bottle.name
    )
  ) {
    return verdict("caution", {
      is: "minded_bottle",
      name: bottle.name,
      very: true,
    });
  }
  if (own.length > 0) {
    return verdict("neutral", {
      is: "same",
      revisit: own.find((liked) =>
        liked.revisit === "would_accept_again"
      )?.revisit ??
        own[0].revisit,
    });
  }

  // 1. What the member marked.
  for (const minded of taste.minded) {
    if ("bottle" in minded) {
      const like = likeness(minded.sheet, sheet, numbers);
      if (
        like.score >= numbers.lines.minded && like.known >= numbers.minKnown &&
        dividingKnown(minded.sheet)
      ) {
        return verdict("caution", {
          is: "minded_bottle",
          name: minded.bottle,
          very: false,
        });
      }
      continue;
    }
    const place = scaleOf(sheet, minded.item);
    if (place !== null && mindedCovers(minded, place)) {
      return verdict("caution", {
        is: "minded",
        item: minded.item,
        side: minded.side,
        from: minded.from,
      });
    }
  }

  // 2. Outside what the member has tried.
  if (!tried.frames.has(sheet.frame)) {
    return verdict("unfamiliar", { is: "frame" });
  }
  for (const item of reader.dividing) {
    const place = scaleOf(sheet, item);
    const range = tried.scales[item];
    const beyond = numbers.beyond[item];
    if (place === null || !range || beyond === undefined) continue;
    if (place - range.high >= beyond.above) {
      return verdict("unfamiliar", { is: "beyond", item, side: "above" });
    }
    if (range.low - place >= beyond.below) {
      return verdict("unfamiliar", { is: "beyond", item, side: "below" });
    }
  }

  // 3. The member took no bottle of the group well.
  if (taste.liked.length === 0) {
    return verdict("neutral", { is: "none_liked" });
  }

  // 4. Very like a liked bottle: over that bottle's own line.
  if (match) return verdict("star", { is: "like", ...comparedBest(match) });

  // 5. Too little is known to compare it with any liked bottle. It is said
  // of the asked bottle unless more is written of it than of every bottle
  // the member recorded.
  if (!best) {
    const stated = (of: Sheet) => {
      const weight = (items: readonly string[]) =>
        items.reduce((sum, item) => sum + numbers.items[item].weight, 0);
      const all = weight(of.asked);
      return all > 0
        ? weight(of.asked.filter((item) => of.items[item])) / all
        : 0;
    };
    const fullest = Math.max(
      ...taste.liked.map((liked) => stated(liked.sheet)),
    );
    return verdict("neutral", {
      is: "thin",
      of: stated(sheet) > fullest ? "recorded" : "asked",
    });
  }

  // 6. Far from every recorded bottle on what the dividing items leave,
  // where enough of both bottles is known to say so.
  const apart = nearestRecorded(sheet, taste);
  if (
    apart && apart.like.score < numbers.lines.far &&
    apart.like.known >= numbers.minKnown
  ) {
    return verdict("unfamiliar", { is: "far", ...compared(apart) });
  }

  return verdict("neutral", { is: "like", ...comparedBest(best) });
}

/**
 * The recorded bottle, liked or not, the asked one comes closest to on what
 * kind of bottle it is. The dividing items weigh nothing here, since they
 * are asked on their own (the range the member has tried), and neither do
 * the makers: a bottle of another house is not for that an unmet kind.
 */
export function nearestRecorded(sheet: Sheet, taste: MemberTaste) {
  const { reader } = taste;
  const besides = Object.fromEntries(
    [...reader.dividing, ...reader.makers].map((item) => [item, 0]),
  );
  const recorded = [
    ...taste.strands.flatMap((strand) =>
      strand.bottles.map((liked) => ({
        name: liked.name,
        sheet: liked.sheet,
        strand: strand.bottles.length,
        weights: strand.weights,
      }))
    ),
    ...taste.minded.flatMap((minded) =>
      "bottle" in minded
        ? [{ name: minded.bottle, sheet: minded.sheet, strand: 0, weights: {} }]
        : []
    ),
  ];
  let nearest:
    | { name: string; sheet: Sheet; strand: number; like: Likeness }
    | null = null;
  for (const { weights, ...bottle } of recorded) {
    const like = likeness(bottle.sheet, sheet, reader.numbers, {
      ...weights,
      ...besides,
    });
    if (!nearest || like.score > nearest.like.score) {
      nearest = { ...bottle, like };
    }
  }
  return nearest;
}
