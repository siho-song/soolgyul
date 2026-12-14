// What a gathering's people get from their faces: the ranks, 지뢰 and 모험,
// 술궁합 and the culprit.
import { same as equal } from "../helpers/assert.ts";
import {
  type Candidate,
  type Face,
  gatheringResult,
  type Person,
} from "../../_shared/gathering/result.ts";
import type { TasteFitBadge } from "../../_shared/contract/api.g.ts";

const KEY: Record<string, TasteFitBadge> = {
  S: "star",
  N: "neutral",
  U: "unfamiliar",
  C: "caution",
};
/** Faces from letters: S 딱 맞음, N 무난, U 낯선, C 아쉬운; a small letter is a guess. */
const faces = (letters: string, closeness: number[] = []): Face[] =>
  [...letters].map((letter, i) => ({
    badge: KEY[letter.toUpperCase()],
    closeness: closeness[i] ?? 0,
    guess: letter !== letter.toUpperCase(),
  }));
const person = (
  id: string,
  lineup: string,
  candidates: string,
  closeness: number[] = [],
): Person => ({
  id,
  lineup: faces(lineup),
  candidates: faces(candidates, closeness),
});
const bottles = (
  ids: string,
  known = "",
  alike: Record<string, string> = {},
): Candidate[] =>
  [...ids].map((id) => ({
    id,
    known: known.includes(id),
    alike: alike[id] ?? null,
  }));
const none = new Set<string>();

Deno.test("gathering: the ranks follow the sum of the faces", () => {
  const result = gatheringResult(
    [person("a", "", "SNU"), person("b", "", "NNS")],
    [],
    bottles("xyz"),
    none,
  );
  // x 3+2, y 2+2, z 1+3
  equal(result.ranks, ["x", "y", "z"]);
});

Deno.test("gathering: a bottle someone minded leaves the ranks, a guessed one stays", () => {
  const minded = gatheringResult(
    [person("a", "", "SS"), person("b", "", "CN")],
    [],
    bottles("xy"),
    none,
  );
  equal(minded.ranks, ["y"]);
  const guessed = gatheringResult(
    [person("a", "", "SS"), person("b", "", "cN")],
    [],
    bottles("xy"),
    none,
  );
  equal(guessed.ranks, ["y", "x"]);
});

Deno.test("gathering: of equal sums the known bottle comes first, then the closer one", () => {
  const result = gatheringResult(
    [person("a", "", "SSS", [0.9, 0.1, 0.5])],
    [],
    bottles("xyz", "yz"),
    none,
  );
  // x is the closest but not known; of the known two z is closer.
  equal(result.ranks, ["z", "y", "x"]);
});

Deno.test("gathering: a higher sum beats a known bottle", () => {
  const result = gatheringResult(
    [person("a", "", "SN")],
    [],
    bottles("xy", "y"),
    none,
  );
  equal(result.ranks, ["x", "y"]);
});

Deno.test("gathering: the bottles picked for the gathering are not ranked", () => {
  const result = gatheringResult(
    [person("a", "", "SSN")],
    [],
    bottles("xyz"),
    new Set(["x"]),
  );
  equal(result.ranks, ["y", "z"]);
});

Deno.test("gathering: the ranks hold two bottles alike", () => {
  const result = gatheringResult(
    [person("a", "", "SSSN")],
    [],
    bottles("wxyz", "", { w: "sb", x: "sb", y: "sb", z: "cab" }),
    none,
  );
  equal(result.ranks, ["w", "x", "z"]);
});

Deno.test("gathering: the crowned person counts three times", () => {
  const people = [person("a", "", "SU"), person("b", "", "US")];
  const candidates = bottles("xy");
  equal(gatheringResult(people, [], candidates, none).ranks, ["x", "y"]);
  equal(gatheringResult(people, [], candidates, none, "b").ranks, ["y", "x"]);
});

Deno.test("gathering: 지뢰 is the lineup bottle most people minded", () => {
  const result = gatheringResult(
    [person("a", "NCC", ""), person("b", "NNC", ""), person("c", "NNN", "")],
    ["l1", "l2", "l3"],
    [],
    none,
  );
  equal(result.mine, { id: "l3", by: ["a", "b"], others: ["l2"] });
  equal(result.adventure, null);
});

Deno.test("gathering: with no 지뢰, 모험 is the bottle farthest from everyone", () => {
  const far = (closeness: number[]): Person => ({
    id: "a",
    lineup: [
      { badge: "unfamiliar", closeness: closeness[0], guess: false },
      { badge: "unfamiliar", closeness: closeness[1], guess: false },
      { badge: "neutral", closeness: 0, guess: false },
    ],
    candidates: [],
  });
  const result = gatheringResult(
    [far([0.4, -0.2]), { ...far([0.1, 0.1]), id: "b" }],
    ["l1", "l2", "l3"],
    [],
    none,
  );
  equal(result.mine, null);
  equal(result.adventure, { id: "l2", others: ["l1"] });
});

Deno.test("gathering: a guess is no ground for 지뢰 or 모험", () => {
  const result = gatheringResult(
    [person("a", "cu", ""), person("b", "NN", "")],
    ["l1", "l2"],
    [],
    none,
  );
  equal(result.mine, null);
  equal(result.adventure, null);
  // Only a's faces are grounded nowhere: with b's they are not unfamiliar to all.
  const alone = gatheringResult(
    [person("a", "uU", "")],
    ["l1", "l2"],
    [],
    none,
  );
  equal(alone.adventure, { id: "l2", others: [] });
});

Deno.test("gathering: 술궁합 is the mean over pairs, an unfamiliar bottle counting half", () => {
  // a–b: (1 + 0.5 + 0 + 1) / 4 = 62.5 → 63
  const two = gatheringResult(
    [person("a", "SNCN", ""), person("b", "NUNS", "")],
    ["1", "2", "3", "4"],
    [],
    none,
  );
  equal(two.chemistry, { percent: 63, step: "middling" });
  equal(
    gatheringResult([person("a", "SN", "")], ["1", "2"], [], none).chemistry,
    null,
  );
  const close = gatheringResult(
    [person("a", "SNNN", ""), person("b", "NNSN", ""), person("c", "NNNU", "")],
    ["1", "2", "3", "4"],
    [],
    none,
  );
  // a–b 100, a–c 87.5, b–c 87.5
  equal(close.chemistry, { percent: 92, step: "close" });
});

Deno.test("gathering: the culprit minded the most bottles, among three or more", () => {
  const people = [
    person("a", "CCN", ""),
    person("b", "NCN", ""),
    person("c", "NNN", ""),
  ];
  equal(
    gatheringResult(people, ["1", "2", "3"], [], none).culprit,
    { person: "a", bottles: 2 },
  );
  equal(
    gatheringResult(people.slice(0, 2), ["1", "2", "3"], [], none).culprit,
    null,
  );
  // Unfamiliar bottles are not counted: nobody minded any.
  equal(
    gatheringResult(
      [person("a", "UUU", ""), person("b", "NNN", ""), person("c", "NNN", "")],
      ["1", "2", "3"],
      [],
      none,
    ).culprit,
    null,
  );
});
