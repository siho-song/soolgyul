import { productRules } from "../catalog/product_rules.g.ts";
import {
  grapeByKey,
  grapeGroupOf,
  grapeKeyOf,
} from "./dictionary/dictionary.ts";

type Range = readonly [number, number];
type Issue =
  | "invalid_grape_list"
  | "duplicate_grape"
  | "overlapping_grape"
  | "unknown_grape"
  | "incomplete_total"
  | "invalid_share"
  | "duplicate_share"
  | "unlisted_grape"
  | "over_total"
  | "no_room_for_grape";

/** A consistent list is still a catalog observation, with no implied vintage or verification. */
export type WineComposition = {
  listed: string[];
  shares: Record<string, Range>;
  status: "unreported" | "partial" | "range" | "complete" | "conflict" | "held";
  issues: Issue[];
  /** Grapes supported for comparison. No main grape is inferred from order. */
  grapes: string[];
  /** Only a known leader, never the first entry of an unresolved blend. */
  leadingGrape: string | null;
};

function percent(value: unknown): Range | null {
  const pair = typeof value === "number" ? [value, value] : value;
  if (!Array.isArray(pair) || pair.length !== 2) return null;
  const [lo, hi] = pair;
  return typeof lo === "number" && typeof hi === "number" &&
      0 < lo && lo <= hi && hi <= 100
    ? [lo, hi]
    : null;
}

// Allow for binary rounding when adding exact decimal percentages.
const ROUNDING = 1e-9;

export function wineComposition(
  keys: unknown,
  rawShares: unknown,
  held: readonly string[] = [],
): WineComposition {
  // Validate before normalization can silently turn two aliases into a
  // single-variety wine, or a malformed list into an empty label lookup.
  const issues = new Set<Issue>();
  const canonical = new Set<string>();
  if (
    keys != null && (!Array.isArray(keys) || keys.length > productRules.maxKeys)
  ) {
    issues.add("invalid_grape_list");
  } else if (Array.isArray(keys)) {
    for (const raw of keys) {
      if (typeof raw !== "string" || !raw.trim()) {
        issues.add("invalid_grape_list");
        continue;
      }
      const key = grapeKeyOf(raw.trim().toLowerCase());
      if (canonical.has(key)) issues.add("duplicate_grape");
      if (!grapeByKey(key) && !grapeGroupOf(key)) issues.add("unknown_grape");
      canonical.add(key);
    }
  }
  const listed = [...canonical];
  const overlap = new Set<string>();
  for (const key of listed) {
    const group = grapeGroupOf(key);
    if (group && canonical.has(group)) {
      issues.add("overlapping_grape");
      overlap.add(group);
      overlap.add(key);
    }
  }
  const listHeld = held.includes("grape_variety_keys");
  const sharesHeld = listHeld || held.includes("grape_shares");
  const entries = new Map<string, Range>();
  const seen = new Set<string>();
  const disputed = new Set<string>();
  if (rawShares != null) {
    if (typeof rawShares !== "object" || Array.isArray(rawShares)) {
      issues.add("invalid_share");
    } else {
      for (const [rawKey, value] of Object.entries(rawShares)) {
        const key = grapeKeyOf(rawKey.trim().toLowerCase());
        if (!listed.includes(key)) issues.add("unlisted_grape");
        const range = percent(value);
        if (!range) {
          issues.add("invalid_share");
          if (value === 0 || (Array.isArray(value) && value[1] === 0)) {
            disputed.add(key);
          }
        }
        if (seen.has(key)) {
          issues.add("duplicate_share");
          entries.delete(key);
        } else if (range) entries.set(key, range);
        seen.add(key);
      }
    }
  }
  const ranges = [...entries.values()];
  const minimum = ranges.reduce((n, [lo]) => n + lo, 0);
  const maximum = ranges.reduce((n, [, hi]) => n + hi, 0);
  if (minimum > 100 + ROUNDING) issues.add("over_total");
  if (minimum >= 100 - ROUNDING) {
    for (const key of listed) {
      if (!seen.has(key)) {
        issues.add("no_room_for_grape");
        disputed.add(key);
      }
    }
  }
  // A known grape without a percentage may account for a remainder.
  // If every named grape already has a percentage, the list needs review.
  if (
    seen.size && listed.every((k) => seen.has(k)) &&
    maximum < 100 - ROUNDING && !issues.size
  ) {
    issues.add("incomplete_total");
  }
  const status = sharesHeld || issues.has("incomplete_total") ||
      (issues.size === 1 && issues.has("unknown_grape"))
    ? "held"
    : issues.size
    ? "conflict"
    : !seen.size
    ? "unreported"
    : seen.size < listed.length
    ? "partial"
    : ranges.some(([lo, hi]) => lo !== hi)
    ? "range"
    : "complete";
  // Stated varieties can cross colours (Pinot Noir in a sparkling wine).
  // The colour filter is only for guesses from a label.
  const grapes = listHeld || issues.has("invalid_grape_list")
    ? []
    : listed.filter((key) =>
      (grapeByKey(key) || grapeGroupOf(key)) &&
      !disputed.has(key) && !overlap.has(key)
    );
  let leadingGrape: string | null = null;
  if (status === "unreported" && listed.length === 1) {
    leadingGrape = grapes[0] ?? null;
  } else if (!sharesHeld && !issues.size) {
    // If only some percentages are known, all undisclosed grapes together
    // can occupy at most the remaining share. Equal shares never break a tie.
    const remaining = Math.max(0, 100 - minimum);
    leadingGrape = grapes.find((key) => {
      const floor = entries.get(key)?.[0] ?? 0;
      return floor > remaining + ROUNDING &&
        listed.every((other) =>
          other === key ||
          floor > (entries.get(other)?.[1] ?? remaining) + ROUNDING
        );
    }) ?? null;
  }
  return {
    leadingGrape,
    listed,
    status,
    issues: [...issues].sort(),
    shares: sharesHeld || issues.size ? {} : Object.fromEntries(entries),
    grapes,
  };
}

/** A filtered or unresolved blend cannot become a single variety by accident. */
export function mainGrape(
  bottle: { grapes: readonly string[]; wine?: WineComposition },
): string | null {
  if (!bottle.wine) return bottle.grapes.length === 1 ? bottle.grapes[0] : null;
  const leader = bottle.wine.leadingGrape;
  return leader && bottle.grapes.includes(leader) ? leader : null;
}
