/**
 * What a wine's name and region say of it: the grapes it is made of and the
 * regional style it falls in (a 바롤로, a 샤블리), as the dictionary's rows
 * are matched to a bottle.
 */
import {
  COLOR_OF_KIND,
  grapeGroupOf,
  grapeKeyOf,
  KINDS_MATCHED_BY_KIND,
  labelGrapes,
  latinWineGrapes,
  regionsUpFrom,
  type Term,
  terms,
} from "./dictionary.ts";

/** A wine as the catalog holds it. */
export type WineBottle = {
  name: string;
  /** red_wine, white_wine … */
  kind_key: string | null;
  /** The catalog's region key (fr_bourgogne_chablis), or null. */
  region_key: string | null;
  /** The grapes the catalog states for it. */
  grape_keys?: readonly string[];
};

const GRAPES: readonly Term[] = terms("grape");
const GRAPE_BY_KEY = new Map(GRAPES.map((grape) => [grape.key, grape]));
const GRAPE_SPELLINGS = GRAPES.flatMap((g) => g.names.label_patterns ?? []);

/**
 * The places from the one right under a country down to the given one, by
 * key: bourgogne, chablis. Empty for a country and for a key the dictionary
 * does not know.
 */
function placesBelowCountry(key: string | null | undefined): string[] {
  return regionsUpFrom(key).filter((place) => place.parent)
    .map((place) => place.key).reverse();
}

/**
 * The places whose bottles are read as the style without the label naming
 * it: its own place, unless the style says other places or none. A style of
 * a whole country (젝트) has no place below its country, so it is read only
 * from the name, and only on a bottle that states no region.
 */
const STYLES = terms("regional_style").map((style) => {
  const keys = style.read_in_regions ??
    (style.region_key ? [style.region_key] : []);
  return { style, places: keys.map(placesBelowCountry) };
});

/**
 * The grapes a wine is made of: the grapes the catalog states for it, or
 * else every grape its name spells. Only grapes of the wine's colour count;
 * a bottle that is no wine has none.
 */
export function grapesOfWine(wine: WineBottle): string[] {
  const color = COLOR_OF_KIND[wine.kind_key ?? ""];
  if (!color) return [];
  // A named group member may have no independent taste row.
  const stated = [...new Set((wine.grape_keys ?? []).map(grapeKeyOf))];
  if (stated.length) {
    return stated.filter((key) =>
      grapeGroupOf(key) || GRAPE_BY_KEY.get(key)?.colors?.includes(color)
    );
  }
  const name = wine.name.toLowerCase();
  const latin = latinWineGrapes(name);
  const keys = [...latin].filter((key) => grapeGroupOf(key));
  for (const grape of GRAPES) {
    if (!grape.colors?.includes(color)) continue;
    const spelled = (grape.names.label_patterns ?? []).some((p) =>
      name.includes(p) && (latin.has(grape.key) || !/\p{Script=Latin}/u.test(p))
    );
    if (spelled) keys.push(grape.key);
  }
  return labelGrapes(keys);
}

/** Every place a word starts in a text. */
function occurrences(text: string, word: string): number[] {
  const out: number[] = [];
  for (let i = text.indexOf(word); i >= 0; i = text.indexOf(word, i + 1)) {
    out.push(i);
  }
  return out;
}

/**
 * True when the name holds the appellation somewhere other than inside a
 * grape's name: "melon de bourgogne" does not name 부르고뉴, while "moscato
 * d'asti" names 모스카토 다스티 although it holds the grape 모스카토.
 */
function namesOutsideGrapes(name: string, pattern: string): boolean {
  const found = occurrences(name, pattern);
  if (!found.length) return false;
  const grapes = GRAPE_SPELLINGS.flatMap((g) =>
    occurrences(name, g).map((i) => [i, i + g.length])
  );
  return found.some((i) =>
    !grapes.some(([s, e]) => s <= i && i + pattern.length <= e)
  );
}

/**
 * The narrowest regional style a wine falls in: one whose place its region
 * is in, or one its name spells unless its region is elsewhere. A style
 * spelled inside a grape's name is not read ("melon de bourgogne").
 */
export function regionalStyleOfWine(wine: WineBottle): string | null {
  const kind = wine.kind_key ?? "";
  const color = KINDS_MATCHED_BY_KIND.has(kind)
    ? undefined
    : COLOR_OF_KIND[kind];
  const region = placesBelowCountry(wine.region_key);
  const label = wine.name.toLowerCase();
  let best: { depth: number; key: string } | null = null;
  for (const { style, places } of STYLES) {
    if (style.kind_keys) {
      if (!style.kind_keys.includes(kind)) continue;
    } else if (!color || (style.color !== color && style.color !== "any")) {
      continue;
    }
    // A word on the label that says the bottle is another kind of wine of
    // the same place (a Frizzante is no Sekt).
    if ((style.not_named ?? []).some((word) => label.includes(word))) continue;
    let depth = Math.max(
      0,
      ...places.filter((place) =>
        place.length > 0 && place.every((key, i) => region[i] === key)
      ).map((place) => place.length),
    );
    const elsewhere = region.length > 0 && places.length > 0 &&
      places.every((place) => place[0] !== region[0]);
    if (
      !elsewhere &&
      (style.names.label_patterns ?? []).some((p) =>
        namesOutsideGrapes(label, p)
      )
    ) depth = Math.max(depth, 2);
    if (depth && (!best || depth >= best.depth)) {
      best = { depth, key: style.key };
    }
  }
  return best?.key ?? null;
}
