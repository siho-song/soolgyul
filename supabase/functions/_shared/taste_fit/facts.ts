/**
 * The bottle's own facts for the detail screen: who makes it, the grape, where
 * it is from, how it is made. Each carries the dictionary's short explanation
 * when the dictionary has one, so a term the reader does not know can be
 * opened.
 */
import {
  caskOrMethodByKey,
  drinkOfKind,
  grapeByKey,
  producerByKey,
  regionByKey,
  regionPath,
  type Term,
} from "../record_reading/dictionary/dictionary.ts";
import { termHelp } from "../record_reading/dictionary/term_help.ts";
import { PEAT_STRENGTH_TERMS } from "./likeness/whisky_sheet.ts";
import type { SensoryProduct } from "../record_reading/record/sensory_record.ts";

import type { TasteFitFact } from "../contract/api.g.ts";
export type { TasteFitFact };

/** A term of the dictionary as a fact of the bottle. */
function factOf(
  kind: TasteFitFact["kind"],
  term: Term,
  drink?: string | null,
): TasteFitFact {
  const help = termHelp(term, drink);
  return {
    kind,
    label: term.names.ko,
    description: help?.description ?? null,
    key: help?.key ?? null,
  };
}

/** What the facts are read from: a catalog product or a bottle's facts reshaped. */
export type FactsSource = Pick<
  SensoryProduct,
  | "producer"
  | "producerKey"
  | "grapeVarietyKeys"
  | "grapeLabels"
  | "wine"
  | "styleKey"
  | "regionKey"
  | "processes"
>;

export function productFacts(product: FactsSource): TasteFitFact[] {
  const facts: TasteFitFact[] = [];
  const maker = producerByKey(product.producerKey);
  const makerName = maker?.names.ko ?? product.producer;
  if (makerName) {
    facts.push(
      maker
        ? factOf("producer", maker)
        : { kind: "producer", label: makerName, description: null, key: null },
    );
  }
  // Two keys of one grape (touriga, touriga_nacional) are one fact.
  const grapes = new Set(product.grapeVarietyKeys ?? []);
  const order = product.grapeLabels ? product.wine?.listed ?? [] : [];
  const seen = new Set<Term | string>();
  for (const key of new Set([...order, ...grapes])) {
    const term = grapeByKey(key);
    if (term) {
      if (!grapes.has(key) || seen.has(term)) continue;
      facts.push(factOf("grape", term));
      seen.add(term);
      continue;
    }
    const label = product.grapeLabels?.[key];
    if (typeof label === "string" && !seen.has(label)) {
      facts.push({ kind: "grape", label, description: null, key: null });
      seen.add(label);
    }
  }
  // A place is told as the bottle's own drink tells it (영동 under a makgeolli is not the wine capital).
  const drink = product.styleKey ? drinkOfKind(product.styleKey) : null;
  const region = regionByKey(product.regionKey);
  if (region) {
    const fact = factOf("region", region, drink);
    // A place the dictionary does not explain is told by where it is.
    facts.push({
      ...fact,
      description: fact.description ?? regionPath(product.regionKey),
    });
  }
  for (const key of product.processes ?? []) {
    // How strongly the malt is peated is the 피트 gauge's to tell.
    if (PEAT_STRENGTH_TERMS.has(key)) continue;
    const term = caskOrMethodByKey(key);
    if (term) facts.push(factOf("process", term));
  }
  return facts;
}
