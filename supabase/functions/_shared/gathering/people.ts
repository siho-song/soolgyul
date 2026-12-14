/**
 * The faces each person of a gathering has of its bottles. A person's taste
 * is read where it can be: a member's records, the lineup bottles picked for
 * this gathering (read as records that say only 다시 마시고 싶다 or 다시 안
 * 마신다), or the bottles standing in for a taste direction. Someone with
 * none of these has no faces and is left out of the result.
 */
import type { RecordForFit } from "../taste_fit/preferences_from_records.ts";
import type {
  TasteFitProductRow,
  TasteFitRepository,
} from "../taste_fit/repository.ts";
import { verdictReader } from "../taste_fit/service.ts";
import type { Face } from "./result.ts";
import type { Seat, StandIn } from "./store.ts";

/** A seat's taste: the records it is read from, and whether they are only a direction's stand-ins. */
export type SeatTaste = { records: RecordForFit[]; standIn: boolean };

const picked = (
  row: TasteFitProductRow,
  revisit: "want_again" | "do_not_want_again",
): RecordForFit => ({
  answers: { revisit, gauges: [], aromas: [] },
  bottle: row.bottle,
});

/**
 * The taste of each seat, by seat id; a seat without one is absent. [rows]
 * holds the lineup's bottles and the stand-ins', by id.
 */
export async function seatTastes(
  repository: TasteFitRepository,
  seats: readonly Seat[],
  rows: ReadonlyMap<string, TasteFitProductRow>,
  standIns: readonly StandIn[],
): Promise<Map<string, SeatTaste>> {
  const own = await Promise.all(
    seats.map((seat) =>
      seat.userId ? repository.loadRecords(seat.userId) : Promise.resolve([])
    ),
  );
  const tastes = new Map<string, SeatTaste>();
  seats.forEach((seat, i) => {
    const of = (
      ids: readonly string[],
      revisit: Parameters<typeof picked>[1],
    ) =>
      ids.flatMap((id) => {
        const row = rows.get(id);
        return row ? [picked(row, revisit)] : [];
      });
    const records = [
      ...own[i],
      ...of(seat.liked, "want_again"),
      ...of(seat.minded, "do_not_want_again"),
    ];
    if (records.length) {
      tastes.set(seat.id, { records, standIn: false });
      return;
    }
    const direction = standIns.find((standIn) =>
      standIn.key === seat.direction
    );
    const stood = direction ? of(direction.drinkIds, "want_again") : [];
    if (stood.length) tastes.set(seat.id, { records: stood, standIn: true });
  });
  return tastes;
}

/** A taste's faces of [bottles], in their order. A stand-in's faces are all guesses. */
export function facesOf(
  taste: SeatTaste,
  bottles: readonly TasteFitProductRow[],
): Face[] {
  const verdictOf = verdictReader(taste.records);
  return bottles.map((row) => {
    const verdict = verdictOf(row);
    return {
      badge: verdict.badge,
      closeness: verdict.closeness,
      guess: taste.standIn || verdict.guess !== undefined,
    };
  });
}
