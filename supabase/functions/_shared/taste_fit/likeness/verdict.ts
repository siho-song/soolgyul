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
 *   2. it lies far beyond the member's range on a dividing scale → 낯선
 *      A frame they never drank is only guessed at (the verdict carries a
 *      `guess`, as a bottle of a kind without a record does): 낯설 것
 *      같아요 where it lies far above their range on a dividing scale, 잘
 *      맞을 것 같아요 where it is over a liked bottle's line for that
 *      frame and shares something of its character, 무난할 것 같아요
 *      otherwise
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
 * The verdict gives its face and, as every verdict does, what it rests on
 * (`reasons`): the facts the bottle shares with the recorded bottle it was
 * held against (its maker, its casks) and a named scale (피트) that both
 * carry, or that puts the bottle outside what the member has drunk. The
 * copy is written from those by copy.ts, in the same words as every other
 * drink's.
 *
 * 아쉬운 comes only from what the member marked, never from a taste they
 * have not drunk; 낯선 says "not met yet", never "disliked". A bottle whose
 * dividing item is unknown is never 딱 맞음: a malt whose smoke nobody
 * wrote down may be a peated one.
 *
 * A frame the member never drank is not 낯선 for that alone: a bourbon to a
 * member of Scotch malts is held against their bottles on what both frames
 * are written by (sheet.ts), and placed among the other guesses by how like
 * them it is. Only smoke far above what they have drunk makes it 낯설 것
 * 같아요. Lying below their range is not asked across frames: to a member
 * of peated malts alone every bourbon would be 낯선. It is 잘 맞을 것
 * 같아요 where it is over the line a liked bottle draws among the bottles
 * of that frame (line.ts) and alike it on an item of its character (its
 * cask, the notes that repeat) that most of that frame does not share with
 * the liked bottle: a bourbon finished in sherry casks beside a sherried
 * malt, and not every bourbon for lacking the smoke an unpeated malt lacks.
 *
 * A dividing item makes a bottle 낯선 in 2 alone. 6 reads what kind of
 * bottle the other items make it (its maker aside), against every recorded
 * bottle whether or not it was liked: how much a bottle was wanted again
 * decides 딱 맞음, not whether its like has been met.
 */
import type { TasteFitBadge } from "../../contract/api.g.ts";
import type { Revisit } from "../../record_reading/answers.ts";
import type { GuessSide, Reason, Verdict } from "../badge_for_bottle.ts";
import { type Fact, factsOf, type FitBottle } from "../fit_bottle.ts";
import {
  type LikedBottle,
  type MemberTaste,
  mindedCovers,
  type MindedSide,
  type Strand,
} from "./member_taste.ts";
import { commonAcross, starLine } from "./line.ts";
import { SURE } from "./numbers.ts";
import {
  type Likeness,
  likeness,
  likenessAcross,
  type Sheet,
} from "./sheet.ts";

/** The liked bottle the asked one comes closest to, and what the two share. */
export type Compared = {
  nearest: string;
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
  /** Too little is known, of the asked bottle or of the member's, to compare the two. */
  | { is: "thin" }
  /** The member recorded bottles of the group and took none of them well. */
  | { is: "none_liked" }
  | { is: "frame" }
  | { is: "beyond"; item: string; side: "above" | "below" }
  | ({ is: "far" } & Compared)
  | { is: "minded_bottle"; name: string; very: boolean }
  | { is: "minded"; item: string; side: MindedSide; from: string };

/** How the likeness verdict reached its face: the rule that gave it, and the recorded bottle it names. */
export type LikenessGround = { basis: Basis };

/** A verdict names at most this many reasons (badge_for_bottle.ts). */
const MOST_REASONS = 3;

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
  // A frame the member never drank is held against their bottles on what
  // both frames are written by.
  const untried = !tried.frames.has(sheet.frame);
  const hold = untried ? likenessAcross : likeness;

  /**
   * Whether a bottle of a frame never drunk is alike a liked bottle on
   * something of its character that tells one bottle of that frame from
   * another: its cask, not the smoke nine bourbons in ten lack.
   */
  const tellsAcross = (liked: Sheet, like: Likeness) => {
    const common = commonAcross(liked, reader, sheet.frame);
    return like.parts.some((part) =>
      reader.character.includes(part.item) &&
      part.closeness >= numbers.said.alike && part.sure > SURE.lent &&
      !common.has(part.item)
    );
  };

  // Among the liked bottles enough is known of to compare: the one it comes
  // closest to, and the closest whose own line it is over.
  let best: Best | null = null;
  let match: Best | null = null;
  for (const strand of taste.strands) {
    for (const liked of strand.bottles) {
      const like = hold(liked.sheet, sheet, numbers, strand.weights);
      if (like.known < numbers.minKnown) continue;
      const effective = like.score * liked.wanted;
      const found = { bottle: liked, strand, like, effective };
      if (!best || effective > best.effective) best = found;
      if (
        effective >= from && (!match || effective > match.effective) &&
        dividingKnown(liked.sheet) &&
        ((!untried && effective >= sure) ||
          effective >= starLine(liked.sheet, reader, sheet.frame)) &&
        (!untried || tellsAcross(liked.sheet, like))
      ) {
        match = found;
      }
    }
  }
  const compared = (
    found: { name: string; sheet: Sheet; strand: number; like: Likeness },
  ): Compared => {
    // A lent value weighs in the score and is never named.
    const weighed = found.like.parts.filter((p) =>
      p.weight > 0 && p.sure > SURE.lent
    );
    return {
      nearest: found.name,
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
  const verdict = (
    badge: TasteFitBadge,
    basis: Basis,
    reasons: readonly Reason[] = [],
    guess?: GuessSide,
  ): Verdict => ({
    badge,
    group: group.name,
    reasons: reasons.slice(0, MOST_REASONS),
    aromas: tags.slice(0, 3),
    closeness: (best?.effective ?? 0) * CLOSENESS_SPAN,
    likeness: { basis },
    ...(guess ? { guess: { from: [group.name], side: guess, liked: {} } } : {}),
  });

  // What a verdict rests on, in the reasons every verdict's copy is written
  // from: a fact the bottle shares with one of the member's bottles, and a
  // named scale (피트) it carries or plainly lacks.
  const facts = factsOf(bottle);
  /**
   * A named scale the bottle carries, or plainly lacks. Held against
   * another bottle it is a reason only where both carry it (two peated
   * malts): that neither does is true of most pairs, and names nothing.
   */
  const scales = (other?: Sheet, only?: string): Reason[] =>
    reader.named.flatMap(
      ({ item, family, carried, absent, absentIn }): Reason[] => {
        const place = scaleOf(sheet, item);
        if (place === null || (only !== undefined && item !== only)) return [];
        const theirs = other ? scaleOf(other, item) : undefined;
        if (theirs === null) return [];
        if (place >= carried && (theirs === undefined || theirs >= carried)) {
          return [{ family }];
        }
        return place <= absent && absentIn.includes(sheet.frame) &&
            theirs === undefined
          ? [{ family, absent: true }]
          : [];
      },
    );
  /** What the bottle shares with one of the member's bottles: the facts it is recognised by, the heaviest first, then the scales. */
  const sharedWith = (
    theirs: { facts: readonly Fact[]; sheet: Sheet },
  ): Reason[] => [
    ...facts.filter((fact) =>
      theirs.facts.some((other) =>
        other.kind === fact.kind && other.key === fact.key
      )
    ).sort((a, b) => b.weight - a.weight).map((fact): Reason => ({
      fact: fact.kind,
      name: fact.name,
    })),
    ...scales(theirs.sheet),
  ];
  const itself = { facts, sheet };

  // 0. The very bottle the member recorded: what they said of it stands,
  // however like or unlike another bottle of theirs it is. Recorded more
  // than once, wanting it again speaks first, then not wanting it.
  const own = taste.liked.filter((liked) => liked.name === bottle.name);
  if (own.some((liked) => liked.revisit === "want_again")) {
    return verdict(
      "star",
      { is: "same", revisit: "want_again" },
      sharedWith(itself),
    );
  }
  if (
    taste.minded.some((minded) =>
      "bottle" in minded && minded.bottle === bottle.name
    )
  ) {
    return verdict(
      "caution",
      { is: "minded_bottle", name: bottle.name, very: true },
      sharedWith(itself),
    );
  }
  if (own.length > 0) {
    const accepted = own.find((liked) =>
      liked.revisit === "would_accept_again"
    );
    return verdict(
      "neutral",
      { is: "same", revisit: (accepted ?? own[0]).revisit },
      sharedWith(itself),
    );
  }

  // 1. What the member marked.
  for (const minded of taste.minded) {
    if ("bottle" in minded) {
      const like = likeness(minded.sheet, sheet, numbers);
      if (
        like.score >= numbers.lines.minded && like.known >= numbers.minKnown &&
        dividingKnown(minded.sheet)
      ) {
        return verdict(
          "caution",
          { is: "minded_bottle", name: minded.bottle, very: false },
          sharedWith(minded),
        );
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
      }, scales(undefined, minded.item));
    }
  }

  // 2. Outside what the member has tried on a dividing scale; a frame they
  // never drank is guessed at.
  for (const item of reader.dividing) {
    const place = scaleOf(sheet, item);
    const range = tried.scales[item];
    const beyond = numbers.beyond[item];
    if (place === null || !range || beyond === undefined) continue;
    if (place - range.high >= beyond.above) {
      return verdict(
        "unfamiliar",
        { is: "beyond", item, side: "above" },
        scales(undefined, item),
        untried ? "different" : undefined,
      );
    }
    if (!untried && range.low - place >= beyond.below) {
      return verdict(
        "unfamiliar",
        { is: "beyond", item, side: "below" },
        scales(undefined, item),
      );
    }
  }
  if (untried) {
    return match
      ? verdict("star", { is: "frame" }, sharedWith(match.bottle), "near")
      : verdict("neutral", { is: "frame" }, [], "plain");
  }

  // 3. The member took no bottle of the group well.
  if (taste.liked.length === 0) {
    return verdict("neutral", { is: "none_liked" });
  }

  // 4. Very like a liked bottle: over that bottle's own line.
  if (match) {
    return verdict(
      "star",
      { is: "like", ...comparedBest(match) },
      sharedWith(match.bottle),
    );
  }

  // 5. Too little is known to compare it with any liked bottle.
  if (!best) return verdict("neutral", { is: "thin" });

  // 6. Far from every recorded bottle on what the dividing items leave,
  // where enough of both bottles is known to say so.
  const apart = nearestRecorded(sheet, taste);
  if (
    apart && apart.like.score < numbers.lines.far &&
    apart.like.known >= numbers.minKnown
  ) {
    return verdict("unfamiliar", { is: "far", ...compared(apart) });
  }

  return verdict(
    "neutral",
    { is: "like", ...comparedBest(best) },
    sharedWith(best.bottle),
  );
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
