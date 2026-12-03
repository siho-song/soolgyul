// The producers' house styles as the database held them when they left the
// dictionary files: tests read them here in place of producer_styles.
import {
  type HouseSpread,
  type ProducerStyleRow,
  rememberHouseSpreads,
  setProducerStyles,
} from "../_shared/record_reading/dictionary/dictionary.ts";
import rows from "./fixtures/producer_styles.json" with { type: "json" };

const ROWS = rows as unknown as ProducerStyleRow[];

const byKey = new Map<string, ProducerStyleRow[]>();
for (const row of ROWS) {
  byKey.set(row.producer_key, [...(byKey.get(row.producer_key) ?? []), row]);
}
for (const [key, list] of byKey) setProducerStyles(key, list);

/** The same counts producer_style_spreads gives, from the rows above. */
const spreads = new Map<string, HouseSpread>();
for (const { category_key, style } of ROWS) {
  const steps: [string, unknown][] = [
    ...Object.entries(style.taste ?? {}),
    ["aroma_intensity", style.aroma_strength],
  ];
  for (const [axis, step] of steps) {
    if (typeof step !== "number") continue;
    const key = `${category_key}:${axis}`;
    const n = spreads.get(key) ??
      { category_key, axis, high: 0, low: 0, all_count: 0 };
    n.all_count++;
    if (step >= 4) n.high++;
    if (step <= 2) n.low++;
    spreads.set(key, n);
  }
}
rememberHouseSpreads([...spreads.values()]);
