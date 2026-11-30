/**
 * The bottle's own facts for the detail screen: who makes it, the grape, where
 * it is from, how it is made. Each carries the dictionary's short explanation
 * when the dictionary has one, so a term the reader does not know can be
 * opened.
 */
import {
  caskOrMethodByKey,
  grapeByKey,
  producerByKey,
  regionByKey,
  regionPath,
  type Term,
} from "../record_reading/dictionary/dictionary.ts";
import { termHelp } from "../record_reading/dictionary/term_help.ts";
import type { SensoryProduct } from "../record_reading/record/sensory_record.ts";

export type TasteFitFact = {
  kind: "producer" | "grape" | "region" | "process";
  label: string;
  /** The dictionary's summary, or null when the term has no explanation. */
  description: string | null;
  /** The dictionary term the reader can save from the explanation, if any. */
  key: string | null;
};

/** A term of the dictionary as a fact of the bottle. */
function factOf(kind: TasteFitFact["kind"], term: Term): TasteFitFact {
  const help = termHelp(term);
  return {
    kind,
    label: term.names.ko,
    description: help?.description ?? null,
    key: help?.key ?? null,
  };
}

export function productFacts(product: SensoryProduct): TasteFitFact[] {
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
  const grapes = new Set(
    (product.grapeVarietyKeys ?? []).flatMap((key) => grapeByKey(key) ?? []),
  );
  for (const term of grapes) facts.push(factOf("grape", term));
  const region = regionByKey(product.regionKey);
  if (region) {
    const fact = factOf("region", region);
    // A place the dictionary does not explain is told by where it is.
    facts.push({
      ...fact,
      description: fact.description ?? regionPath(product.regionKey),
    });
  }
  for (const key of product.processes ?? []) {
    const term = caskOrMethodByKey(key);
    if (term) facts.push(factOf("process", term));
  }
  return facts;
}
