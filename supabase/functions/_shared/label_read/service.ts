// A bottle the label search did not find: the model reads its label, and the
// reading is kept, with the photo, for the drink to be added. When the
// reading settles a drink of the four kinds, a temporary drink is published
// from it and shown as found; otherwise the bottle stays 준비 중.
import type { Drink } from "../contract/api.g.ts";
import type { LabelReader, LabelReading } from "./reader.ts";
import type { LabelReadStore } from "./store.ts";
import { temporaryDrinkOf } from "./temporary_drink.ts";

/** The drink to show for a bottle the search did not find, or null. */
export type UnfoundLabel = (
  photo: string,
  lines: readonly string[],
) => Promise<Drink | null>;

/** How long the reading may take before the bottle stays 준비 중; it answers in 1–3 s. */
const READ_WAIT_MS = 9_000;

export function unfoundLabelOf(
  reader: LabelReader,
  store: LabelReadStore,
  waitMs = READ_WAIT_MS,
): UnfoundLabel {
  return async (photo, lines) => {
    const started = Date.now();
    let timer: ReturnType<typeof setTimeout> | undefined;
    const late = new Promise<never>((_, reject) => {
      timer = setTimeout(() => reject(new Error("label_read_late")), waitMs);
    });
    // The photo is stored while the label is read. A bottle the model could
    // not read is kept too, for research.
    const saved = store.savePhoto(photo);
    let reading: LabelReading | null = null;
    let unread: string | null = null;
    try {
      reading = (await Promise.race([reader.readLabel(photo), late])).reading;
    } catch (error) {
      unread = String(error).slice(0, 120);
    } finally {
      clearTimeout(timer);
    }
    const drink = reading === null ? null : temporaryDrinkOf(reading);
    const path = await saved;
    let shown: Drink | null = null;
    try {
      shown = await store.keep(lines, reading ?? { unread }, path, drink);
    } catch (error) {
      if (path !== null) await store.deletePhoto(path).catch(() => {});
      unread ??= `not_kept: ${String(error).slice(0, 100)}`;
    }
    console.log(JSON.stringify({
      event: "label_read",
      style: reading?.style ?? null,
      settled: reading?.settled ?? false,
      shown: shown?.id ?? null,
      unread,
      ms: Date.now() - started,
    }));
    return shown;
  };
}
