/**
 * What a gathering's people get from their faces of the bottles: the ranks,
 * the bottle to leave out or the one that would be an adventure, how close
 * their tastes are, and who makes the shopping hard. Pure: the faces come
 * from the fit check (people.ts), the bottles from the catalog.
 *
 * - Ranks are drawn from the candidates. A bottle one of them minded is left
 *   out; the rest are ordered by the sum of their faces, then the known
 *   bottles before the others, then by how close they come. The bottles the
 *   people picked a moment ago are theirs already and are shown apart.
 * - 지뢰 and 모험 are drawn from the lineup everyone knows: a bottle someone
 *   minded, or, when there is none, one unfamiliar to all of them.
 * - A face that is only a guess (from records of other kinds, or from a
 *   taste direction's stand-in bottles) counts in the sums and says nothing
 *   of 지뢰, 모험 or who makes the shopping hard.
 */
import type { TasteFitBadge } from "../contract/api.g.ts";
import {
  ALIKE_IN_RANKS,
  CHEMISTRY_CLOSE,
  CHEMISTRY_MIDDLING,
  CROWN_WEIGHT,
  POINTS,
  RANKS,
  UNFAMILIAR_BETWEEN_TWO,
} from "./numbers.ts";

/** One person's face of one bottle. */
export type Face = {
  badge: TasteFitBadge;
  /** How close the bottle comes among those of its face, higher closer. */
  closeness: number;
  /** A guess: counted in the sums, no ground for 지뢰, 모험 or the culprit. */
  guess: boolean;
};

/** A person whose taste is known, with their faces of the lineup and of the candidates, each in the bottles' order. */
export type Person = {
  id: string;
  lineup: readonly Face[];
  candidates: readonly Face[];
};

export type Candidate = {
  id: string;
  /** Hand-marked as known, or one of the home lineups: before the others where the sums are equal. */
  known: boolean;
  /** What makes two bottles alike for the ranks (a wine's grapes, a whisky's distillery, a sake's brewery); null for none. */
  alike: string | null;
};

export type ChemistryStep = "close" | "middling" | "apart";

export type GatheringResult = {
  /** The candidates' ids in rank order, at most RANKS. */
  ranks: string[];
  /** The lineup bottle to leave out: who minded it, and the other minded bottles after it. */
  mine: { id: string; by: string[]; others: string[] } | null;
  /** With no 지뢰: the lineup bottle farthest from everyone, and the others unfamiliar to all after it. */
  adventure: { id: string; others: string[] } | null;
  /** How alike the people's tastes are, in percent; null for fewer than two. */
  chemistry: { percent: number; step: ChemistryStep } | null;
  /** Of three or more: the one person who minded the most lineup bottles. */
  culprit: { person: string; bottles: number } | null;
};

const ground = (face: Face) => !face.guess;

function ranksOf(
  people: readonly Person[],
  candidates: readonly Candidate[],
  picked: ReadonlySet<string>,
  crown: string | null,
): string[] {
  const weight = (person: Person) => person.id === crown ? CROWN_WEIGHT : 1;
  const scored = candidates.flatMap((candidate, i) => {
    if (picked.has(candidate.id)) return [];
    const faces = people.map((person) => person.candidates[i]);
    if (faces.some((face) => ground(face) && face.badge === "caution")) {
      return [];
    }
    let points = 0, closeness = 0;
    people.forEach((person, p) => {
      points += weight(person) * POINTS[faces[p].badge];
      closeness += weight(person) * faces[p].closeness;
    });
    return [{ candidate, points, closeness, place: i }];
  });
  scored.sort((a, b) =>
    b.points - a.points ||
    Number(b.candidate.known) - Number(a.candidate.known) ||
    b.closeness - a.closeness || a.place - b.place
  );
  const taken = new Map<string, number>();
  const ranks: string[] = [];
  for (const { candidate } of scored) {
    if (candidate.alike !== null) {
      const alike = taken.get(candidate.alike) ?? 0;
      if (alike >= ALIKE_IN_RANKS) continue;
      taken.set(candidate.alike, alike + 1);
    }
    ranks.push(candidate.id);
    if (ranks.length === RANKS) break;
  }
  return ranks;
}

function mineOf(people: readonly Person[], lineup: readonly string[]) {
  const minded = lineup.flatMap((id, i) => {
    const by = people.filter((person) =>
      ground(person.lineup[i]) && person.lineup[i].badge === "caution"
    ).map((person) => person.id);
    return by.length ? [{ id, by, place: i }] : [];
  });
  if (!minded.length) return null;
  const [first, ...others] = [...minded].sort((a, b) =>
    b.by.length - a.by.length || a.place - b.place
  );
  return { id: first.id, by: first.by, others: others.map((b) => b.id) };
}

function adventureOf(people: readonly Person[], lineup: readonly string[]) {
  const far = lineup.flatMap((id, i) => {
    const grounded = people.filter((person) => ground(person.lineup[i]));
    if (
      !grounded.length ||
      !grounded.every((person) => person.lineup[i].badge === "unfamiliar")
    ) return [];
    const closeness = grounded.reduce(
      (sum, person) => sum + person.lineup[i].closeness,
      0,
    );
    return [{ id, closeness, place: i }];
  });
  if (!far.length) return null;
  const [first, ...others] = [...far].sort((a, b) =>
    a.closeness - b.closeness || a.place - b.place
  );
  return { id: first.id, others: others.map((b) => b.id) };
}

const between = (face: Face) =>
  face.badge === "star" || face.badge === "neutral"
    ? 1
    : face.badge === "unfamiliar"
    ? UNFAMILIAR_BETWEEN_TWO
    : 0;

function chemistryOf(people: readonly Person[], bottles: number) {
  if (people.length < 2 || bottles === 0) return null;
  let sum = 0, pairs = 0;
  for (let a = 0; a < people.length; a++) {
    for (let b = a + 1; b < people.length; b++) {
      let pair = 0;
      for (let i = 0; i < bottles; i++) {
        pair += Math.min(
          between(people[a].lineup[i]),
          between(people[b].lineup[i]),
        );
      }
      sum += pair / bottles;
      pairs++;
    }
  }
  const percent = Math.round(100 * sum / pairs);
  const step: ChemistryStep = percent >= CHEMISTRY_CLOSE
    ? "close"
    : percent >= CHEMISTRY_MIDDLING
    ? "middling"
    : "apart";
  return { percent, step };
}

function culpritOf(people: readonly Person[]) {
  if (people.length < 3) return null;
  const counts = people.map((person) =>
    person.lineup.filter((face) => ground(face) && face.badge === "caution")
      .length
  );
  const most = Math.max(...counts);
  if (most === 0 || counts.filter((count) => count === most).length > 1) {
    return null;
  }
  return { person: people[counts.indexOf(most)].id, bottles: most };
}

/**
 * The result for [people], all of whom have a taste. [lineup] is the lineup
 * bottles' ids in the list's order, [picked] the bottles they picked for
 * this gathering, [crown] the person who counts more, if any.
 */
export function gatheringResult(
  people: readonly Person[],
  lineup: readonly string[],
  candidates: readonly Candidate[],
  picked: ReadonlySet<string>,
  crown: string | null = null,
): GatheringResult {
  if (!people.length) {
    return {
      ranks: [],
      mine: null,
      adventure: null,
      chemistry: null,
      culprit: null,
    };
  }
  const mine = mineOf(people, lineup);
  return {
    ranks: ranksOf(people, candidates, picked, crown),
    mine,
    adventure: mine ? null : adventureOf(people, lineup),
    chemistry: chemistryOf(people, lineup.length),
    culprit: culpritOf(people),
  };
}
