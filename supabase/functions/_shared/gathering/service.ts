/**
 * 같이 마실 술 as its endpoints answer it: making a gathering, the
 * invitation, joining, picking, and the gathering as its screen shows it.
 * The result is worked out on every look from the people's records and
 * picks as they are now; nothing of it is stored.
 */
import { SoolgyulHttpError } from "../http.ts";
import { UUID_PATTERN } from "../contract.ts";
import type {
  CreateGatheringRequest,
  Drink,
  GatheringInvite,
  GatheringSummary,
  GatheringView,
  JoinGatheringAnswer,
  JoinGatheringRequest,
} from "../contract/api.g.ts";
import type {
  TasteFitProductRow,
  TasteFitRepository,
} from "../taste_fit/repository.ts";
import {
  BUDGET_BANDS,
  GATHERING_KINDS,
  type GatheringKind,
  MAX_LIKED,
  MAX_MINDED,
  MAX_PEOPLE,
  RANKS_FOR_GUESTS,
  STYLE_CHIPS,
} from "./numbers.ts";
import { facesOf, seatTastes } from "./people.ts";
import { gatheringResult, type Person } from "./result.ts";
import type { Gathering, GatheringStore, Seat } from "./store.ts";

/** Who asks: a signed-in member, or a web guest holding a seat's key ("<seat id>.<key>"). */
export type Caller = { userId: string } | { seat: string };

export type GatheringParts = {
  store: GatheringStore;
  fit: TasteFitRepository;
  now?: () => Date;
};

const refuse = (status: number, code: string) =>
  new SoolgyulHttpError(status, code);

async function sha256(text: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(text),
  );
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

/** The caller's seat in [gathering]; null when they hold none. */
async function seatOf(
  gathering: Gathering,
  caller: Caller,
): Promise<Seat | null> {
  if ("userId" in caller) {
    return gathering.seats.find((seat) => seat.userId === caller.userId) ??
      null;
  }
  const dot = caller.seat.indexOf(".");
  if (dot < 0) return null;
  const seat = gathering.seats.find((s) => s.id === caller.seat.slice(0, dot));
  if (!seat?.keyHash) return null;
  return seat.keyHash === await sha256(caller.seat.slice(dot + 1))
    ? seat
    : null;
}

/** The gathering and the caller's seat in it; a gathering the caller is not in is not found. */
async function seated(
  store: GatheringStore,
  id: unknown,
  caller: Caller,
): Promise<{ gathering: Gathering; seat: Seat }> {
  if (typeof id !== "string" || !UUID_PATTERN.test(id)) {
    throw refuse(404, "gathering_not_found");
  }
  const gathering = await store.byId(id);
  const seat = gathering && await seatOf(gathering, caller);
  if (!gathering || !seat) throw refuse(404, "gathering_not_found");
  return { gathering, seat };
}

/** What a web guest is shown of a rank kept back: enough to be curious, not its name. */
const peekOf = (rank: { drink: Drink; price_won: number | null }) => ({
  photo_url: rank.drink.photo_url,
  style_label: rank.drink.style_label,
  price_floor_won: rank.price_won === null
    ? null
    : Math.floor(rank.price_won / 10_000) * 10_000,
});

const isOpen = (gathering: Gathering, now: Date) =>
  new Date(gathering.closesAt).getTime() > now.getTime();

function kindOf(value: unknown): GatheringKind {
  if (!GATHERING_KINDS.includes(value as GatheringKind)) {
    throw refuse(400, "gathering_kind_invalid");
  }
  return value as GatheringKind;
}

/** A chip's key of the kind, or null for none chosen. */
function budgetOf(kind: GatheringKind, value: unknown): string | null {
  if (value === null || value === undefined) return null;
  if (!BUDGET_BANDS[kind].some((band) => band.key === value)) {
    throw refuse(400, "gathering_budget_invalid");
  }
  return value as string;
}

function styleOf(kind: GatheringKind, value: unknown): string | null {
  if (value === null || value === undefined) return null;
  if (!STYLE_CHIPS[kind].includes(value as string)) {
    throw refuse(400, "gathering_style_invalid");
  }
  return value as string;
}

export async function createGathering(
  { store }: GatheringParts,
  userId: string,
  body: Partial<Record<keyof CreateGatheringRequest, unknown>>,
): Promise<{ id: string }> {
  const name = typeof body.name === "string" ? body.name.trim() : "";
  if (name.length < 1 || name.length > 40) {
    throw refuse(400, "gathering_name_invalid");
  }
  const meetOn = body.meet_on ?? null;
  if (
    meetOn !== null &&
    !(typeof meetOn === "string" && /^\d{4}-\d{2}-\d{2}$/.test(meetOn) &&
      !Number.isNaN(Date.parse(meetOn)))
  ) {
    throw refuse(400, "gathering_date_invalid");
  }
  const kind = kindOf(body.kind);
  return {
    id: await store.create({
      userId,
      name,
      meetOn: meetOn as string | null,
      kind,
      budgetKey: budgetOf(kind, body.budget),
      styleKey: styleOf(kind, body.style),
    }),
  };
}

/** What the invitation page shows of a link, to anyone who holds it. */
export async function gatheringInvite(
  { store, fit, now = () => new Date() }: GatheringParts,
  token: string | null,
): Promise<GatheringInvite> {
  const gathering = token ? await store.byToken(token) : null;
  if (!gathering) throw refuse(404, "gathering_not_found");
  // Whose taste is in: a member's records, or what a person picked here.
  const records = await Promise.all(
    gathering.seats.map((seat) =>
      seat.userId ? fit.loadRecords(seat.userId) : Promise.resolve([])
    ),
  );
  const tasted = gathering.seats.filter((seat, i) =>
    records[i].length > 0 || seat.liked.length > 0 || seat.minded.length > 0 ||
    seat.direction !== null
  );
  return {
    name: gathering.name,
    host_name:
      gathering.seats.find((seat) => seat.userId === gathering.hostUserId)
        ?.name ?? null,
    meet_on: gathering.meetOn,
    kind: gathering.kind,
    open: isOpen(gathering, now()),
    full: gathering.seats.length >= MAX_PEOPLE,
    people: tasted.flatMap((seat) => seat.name ? [seat.name] : []),
  };
}

/**
 * Joins by the link's token or the typed code. A member joins as
 * themselves; without a session a guest joins with a name and their word
 * that they are of age, and is handed the key of their seat once.
 */
export async function joinGathering(
  { store }: GatheringParts,
  userId: string | null,
  body: Partial<Record<keyof JoinGatheringRequest, unknown>>,
): Promise<JoinGatheringAnswer> {
  const token = typeof body.token === "string" && body.token
    ? body.token
    : null;
  const code = typeof body.code === "string" && /^\d{6}$/.test(body.code)
    ? body.code
    : null;
  if (userId !== null) {
    if (!token && !code) throw refuse(400, "gathering_invitation_invalid");
    const take = body.take_seat ?? null;
    if (
      take !== null && !(typeof take === "string" && UUID_PATTERN.test(take))
    ) {
      throw refuse(400, "gathering_seat_invalid");
    }
    const answer = await store.join(token ? { token } : { code: code! }, {
      userId,
      takeSeatId: take as string | null,
      asNew: body.as_new === true,
    });
    return "gathering_id" in answer
      ? { status: answer.status, gathering_id: answer.gathering_id }
      : answer;
  }
  // A guest comes by the link only: a code is typed in the app.
  if (!token) throw refuse(400, "gathering_invitation_invalid");
  const guest = body.guest as { name?: unknown; adult?: unknown } | undefined;
  const name = typeof guest?.name === "string" ? guest.name.trim() : "";
  if (name.length < 1 || name.length > 12) {
    throw refuse(400, "gathering_guest_name_invalid");
  }
  if (guest?.adult !== true) throw refuse(400, "adult_confirmation_required");
  const key = crypto.randomUUID().replaceAll("-", "") +
    crypto.randomUUID().replaceAll("-", "");
  const answer = await store.join({ token }, {
    guestName: name,
    keyHash: await sha256(key),
  });
  return "gathering_id" in answer
    ? {
      status: answer.status,
      gathering_id: answer.gathering_id,
      seat: `${answer.member_id}.${key}`,
    }
    : answer;
}

const uuids = (value: unknown, most: number): string[] | null =>
  Array.isArray(value) && value.length <= most &&
    value.every((id) => typeof id === "string" && UUID_PATTERN.test(id)) &&
    new Set(value).size === value.length
    ? value as string[]
    : null;

/** The lineup bottles the caller liked and minded, or the taste direction of one who knows none of them. */
export async function setGatheringPicks(
  { store }: GatheringParts,
  caller: Caller,
  body: Record<string, unknown>,
): Promise<void> {
  const { gathering, seat } = await seated(store, body.id, caller);
  const liked = uuids(body.liked ?? [], MAX_LIKED);
  const minded = uuids(body.minded ?? [], MAX_MINDED);
  if (!liked || !minded || liked.some((id) => minded.includes(id))) {
    throw refuse(400, "gathering_picks_invalid");
  }
  const lineup = new Set(
    (await store.lineup(gathering.kind)).map((drink) => drink.id),
  );
  if ([...liked, ...minded].some((id) => !lineup.has(id))) {
    throw refuse(400, "gathering_picks_invalid");
  }
  const direction = body.direction ?? null;
  if (
    direction !== null &&
    !(await store.standIns(gathering.kind)).some((s) => s.key === direction)
  ) {
    throw refuse(400, "gathering_direction_invalid");
  }
  await store.setPicks(seat.id, {
    liked,
    minded,
    direction: direction as string | null,
  });
}

/** The seat [memberId] of the gathering; not found when it is none of its seats. */
function otherSeat(gathering: Gathering, memberId: unknown): Seat {
  const seat = gathering.seats.find((s) => s.id === memberId);
  if (!seat) throw refuse(404, "gathering_member_not_found");
  return seat;
}

/** The host takes someone out; nobody else can, and the host stays. */
export async function removeFromGathering(
  { store }: GatheringParts,
  userId: string,
  body: Record<string, unknown>,
): Promise<void> {
  const { gathering } = await seated(store, body.id, { userId });
  if (gathering.hostUserId !== userId) throw refuse(403, "gathering_host_only");
  const seat = otherSeat(gathering, body.member_id);
  if (seat.userId === userId) throw refuse(400, "gathering_host_stays");
  await store.removeSeat(seat.id);
}

/** The caller leaves; the host's gathering has no one to hand it to, so the host stays. */
export async function leaveGathering(
  { store }: GatheringParts,
  caller: Caller,
  body: Record<string, unknown>,
): Promise<void> {
  const { gathering, seat } = await seated(store, body.id, caller);
  if (seat.userId === gathering.hostUserId) {
    throw refuse(400, "gathering_host_stays");
  }
  await store.removeSeat(seat.id);
}

export async function reportInGathering(
  { store }: GatheringParts,
  caller: Caller,
  body: Record<string, unknown>,
): Promise<void> {
  const { gathering, seat } = await seated(store, body.id, caller);
  const reported = otherSeat(gathering, body.member_id);
  if (reported.id === seat.id) throw refuse(400, "gathering_member_invalid");
  await store.report(gathering.id, seat.userId, reported, reported.name ?? "-");
}

/** A member stops seeing someone's name: another member's everywhere, a guest's in this gathering. */
export async function blockInGathering(
  { store }: GatheringParts,
  userId: string,
  body: Record<string, unknown>,
): Promise<void> {
  const { gathering, seat } = await seated(store, body.id, { userId });
  const blocked = otherSeat(gathering, body.member_id);
  if (blocked.id === seat.id) throw refuse(400, "gathering_member_invalid");
  await store.block(userId, blocked);
}

export async function myGatherings(
  { store, now = () => new Date() }: GatheringParts,
  userId: string,
): Promise<GatheringSummary[]> {
  return (await store.ofUser(userId)).map((gathering) => ({
    id: gathering.id,
    name: gathering.name,
    meet_on: gathering.meetOn,
    kind: gathering.kind,
    people: gathering.seats.length,
    open: isOpen(gathering, now()),
    is_host: gathering.hostUserId === userId,
  }));
}

/**
 * The gathering as its screen shows it to the caller. [body] may carry the
 * chips chosen on the screen (budget, style: null for none, left out for the
 * gathering's own) and the crowned person.
 */
export async function gatheringView(
  { store, fit, now = () => new Date() }: GatheringParts,
  caller: Caller,
  body: Record<string, unknown>,
): Promise<GatheringView> {
  const { gathering, seat: mySeat } = await seated(store, body.id, caller);
  const kind = gathering.kind;
  const budget = "budget" in body
    ? budgetOf(kind, body.budget)
    : gathering.budgetKey;
  const style = "style" in body
    ? styleOf(kind, body.style)
    : gathering.styleKey;
  const band = BUDGET_BANDS[kind].find((b) => b.key === budget) ?? null;

  const [lineup, standIns, candidates, blocked] = await Promise.all([
    store.lineup(kind),
    store.standIns(kind),
    store.candidates(kind, style, band?.from ?? null, band?.to ?? null),
    "userId" in caller
      ? store.blockedBy(caller.userId)
      : Promise.resolve({ users: [], seats: [] }),
  ]);
  const rows = new Map(
    (await fit.loadProducts([
      ...new Set([
        ...lineup.map((drink) => drink.id),
        ...standIns.flatMap((standIn) => standIn.drinkIds),
        ...candidates.map((candidate) => candidate.id),
      ]),
    ])).map((row) => [row.id, row]),
  );
  // A bottle the fit cannot read (unpublished since) is in neither list.
  const has = <T extends { id: string }>(bottle: T) => rows.has(bottle.id);
  const lineupShown = lineup.filter(has);
  const judged = candidates.filter(has);
  const rowsOf = (bottles: readonly { id: string }[]) =>
    bottles.map((bottle) => rows.get(bottle.id) as TasteFitProductRow);

  const tastes = await seatTastes(fit, gathering.seats, rows, standIns);
  const lineupRows = rowsOf(lineupShown), judgedRows = rowsOf(judged);
  const people: Person[] = gathering.seats.flatMap((seat) => {
    const taste = tastes.get(seat.id);
    return taste
      ? [{
        id: seat.id,
        lineup: facesOf(taste, lineupRows),
        candidates: facesOf(taste, judgedRows),
      }]
      : [];
  });
  // The crown and the later ranks are the app's: a web guest gets neither.
  const guest = !("userId" in caller);
  const crown = !guest && people.some((person) => person.id === body.crown)
    ? body.crown as string
    : null;
  const picked = new Set(gathering.seats.flatMap((seat) => seat.liked));
  const drinkOf = new Map(lineupShown.map((drink) => [drink.id, drink]));

  let result: GatheringView["result"] = null;
  // One person's taste is their own list; a gathering's result needs two.
  if (people.length >= 2) {
    const worked = gatheringResult(
      people,
      lineupShown.map((drink) => drink.id),
      judged,
      picked,
      crown,
    );
    const ranked = new Map(
      (await store.drinks(worked.ranks)).map((drink) => [drink.id, drink]),
    );
    const priceOf = new Map(judged.map((c) => [c.id, c.price_won]));
    const shown = (id: string) => drinkOf.get(id) as Drink;
    const ranks = worked.ranks.flatMap((id) => {
      const drink = ranked.get(id);
      return drink ? [{ drink, price_won: priceOf.get(id) ?? null }] : [];
    });
    const shownRanks = guest ? ranks.slice(0, RANKS_FOR_GUESTS) : ranks;
    result = {
      ranks: shownRanks,
      locked_ranks: ranks.length - shownRanks.length,
      ...(ranks.length > shownRanks.length
        ? { locked_peek: peekOf(ranks[shownRanks.length]) }
        : {}),
      ours: lineupShown.filter((drink) => picked.has(drink.id)),
      mine: worked.mine && {
        drink: shown(worked.mine.id),
        by: worked.mine.by,
        more: worked.mine.others.length,
        others: worked.mine.others.map(shown),
      },
      adventure: worked.adventure && {
        drink: shown(worked.adventure.id),
        more: worked.adventure.others.length,
        others: worked.adventure.others.map(shown),
      },
      chemistry: worked.chemistry,
      culprit: worked.culprit,
      crown,
    };
  }

  const hidden = (seat: Seat) =>
    seat.userId
      ? blocked.users.includes(seat.userId)
      : blocked.seats.includes(seat.id);
  return {
    id: gathering.id,
    name: gathering.name,
    meet_on: gathering.meetOn,
    kind,
    open: isOpen(gathering, now()),
    is_host: mySeat.userId === gathering.hostUserId,
    my_seat_id: mySeat.id,
    invite: { code: gathering.inviteCode, token: gathering.inviteToken },
    budget: { chosen: budget, chips: BUDGET_BANDS[kind].map((b) => b.key) },
    style: { chosen: style, chips: [...STYLE_CHIPS[kind]] },
    people: gathering.seats.map((seat) => ({
      id: seat.id,
      name: hidden(seat) ? null : seat.name,
      is_me: seat.id === mySeat.id,
      is_host: seat.userId === gathering.hostUserId,
      is_guest: seat.userId === null,
      has_taste: tastes.has(seat.id),
      hidden: hidden(seat),
    })),
    lineup: lineupShown,
    directions: standIns.map(({ key, label, hint }) => ({ key, label, hint })),
    my_picks: {
      liked: mySeat.liked,
      minded: mySeat.minded,
      direction: mySeat.direction,
    },
    result,
  };
}
