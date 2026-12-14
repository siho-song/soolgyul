/**
 * What 같이 마실 술 keeps and reads, with the service role: a gathering and
 * its seats, joining, what a seat picked, blocks and reports, and the
 * bottles its result is drawn from. Nothing of a result is kept.
 */
import {
  callRpc,
  DatabaseError,
  type ServiceRest,
  serviceRest,
} from "../database/service_rest.ts";
import { boundedFetch } from "../supabase.ts";
import type { Drink } from "../contract/api.g.ts";
import {
  CANDIDATES_JUDGED,
  type GatheringKind,
  LINEUP_OF,
  MAX_PEOPLE,
  OPEN_DAYS_WITHOUT_DATE,
  WRONG_CODE_WINDOW_MINUTES,
  WRONG_CODES_ALLOWED,
} from "./numbers.ts";

/** One seat: a member's (userId) or a web guest's (keyHash). */
export type Seat = {
  id: string;
  userId: string | null;
  /** The member's display name or the guest's name; null for a member without one yet. */
  name: string | null;
  keyHash: string | null;
  liked: string[];
  minded: string[];
  direction: string | null;
};

export type Gathering = {
  id: string;
  hostUserId: string;
  name: string;
  meetOn: string | null;
  kind: GatheringKind;
  budgetKey: string | null;
  styleKey: string | null;
  inviteCode: string | null;
  inviteToken: string;
  closesAt: string;
  /** In the order they joined; the host first. */
  seats: Seat[];
};

export type NewGathering = {
  userId: string;
  name: string;
  meetOn: string | null;
  kind: GatheringKind;
  budgetKey: string | null;
  styleKey: string | null;
};

/** How a join ended (the database function's statuses). */
export type JoinAnswer =
  | { status: "joined" | "already"; gathering_id: string; member_id: string }
  | { status: "choose_seat"; seats: { id: string; name: string }[] }
  | {
    status: "not_found" | "closed" | "full" | "tries_exceeded" | "seat_taken";
  };

export type JoinAs =
  | { userId: string; takeSeatId: string | null; asNew: boolean }
  | { guestName: string; keyHash: string };

export type CandidateRow = {
  id: string;
  known: boolean;
  alike: string | null;
  price_won: number;
};

/** A taste direction and the bottles standing in for it. */
export type StandIn = {
  key: string;
  label: string;
  /** One line saying what the direction tastes like. */
  hint: string;
  drinkIds: string[];
};

export interface GatheringStore {
  create(gathering: NewGathering): Promise<string>;
  byId(id: string): Promise<Gathering | null>;
  byToken(token: string): Promise<Gathering | null>;
  /** The member's gatherings, newest first. */
  ofUser(userId: string): Promise<Gathering[]>;
  join(
    invitation: { token: string } | { code: string },
    as: JoinAs,
  ): Promise<JoinAnswer>;
  setPicks(
    seatId: string,
    picks: { liked: string[]; minded: string[]; direction: string | null },
  ): Promise<void>;
  removeSeat(seatId: string): Promise<void>;
  /** The members and the guest seats [userId] blocked. */
  blockedBy(userId: string): Promise<{ users: string[]; seats: string[] }>;
  block(userId: string, seat: Seat): Promise<void>;
  report(
    gatheringId: string,
    reporterUserId: string | null,
    seat: Seat,
    name: string,
  ): Promise<void>;
  /** The lineup the kind's people pick from, in its order. */
  lineup(kind: GatheringKind): Promise<Drink[]>;
  standIns(kind: GatheringKind): Promise<StandIn[]>;
  candidates(
    kind: GatheringKind,
    styleKey: string | null,
    priceFrom: number | null,
    priceTo: number | null,
  ): Promise<CandidateRow[]>;
  drinks(ids: readonly string[]): Promise<Drink[]>;
}

type Row = Record<string, unknown>;

const SEATS = "seats:drink_gathering_members(id,user_id,guest_name," +
  "guest_key_hash,liked_item_ids,minded_item_ids,taste_direction,joined_at," +
  "member:users(display_name))";
const GATHERING =
  "id,host_user_id,name,meet_on,category_key,budget_key,style_key," +
  `invite_code,invite_token,closes_at,created_at,${SEATS}`;

const text = (value: unknown) => typeof value === "string" ? value : null;
const ids = (value: unknown) =>
  Array.isArray(value) ? value.filter((v) => typeof v === "string") : [];

function gatheringOf(row: Row): Gathering {
  const seats = (Array.isArray(row.seats) ? row.seats as Row[] : [])
    .sort((a, b) => String(a.joined_at).localeCompare(String(b.joined_at)))
    .map((seat): Seat => {
      const display = text((seat.member as Row | null)?.display_name)?.trim();
      return {
        id: String(seat.id),
        userId: text(seat.user_id),
        name: text(seat.user_id) ? display || null : text(seat.guest_name),
        keyHash: text(seat.guest_key_hash),
        liked: ids(seat.liked_item_ids),
        minded: ids(seat.minded_item_ids),
        direction: text(seat.taste_direction),
      };
    });
  return {
    id: String(row.id),
    hostUserId: String(row.host_user_id),
    name: String(row.name),
    meetOn: text(row.meet_on),
    kind: row.category_key as GatheringKind,
    budgetKey: text(row.budget_key),
    styleKey: text(row.style_key),
    inviteCode: text(row.invite_code),
    inviteToken: String(row.invite_token),
    closesAt: String(row.closes_at),
    seats,
  };
}

export class SupabaseGatheringStore implements GatheringStore {
  private readonly rest: ServiceRest;

  constructor(
    supabaseUrl: string,
    serviceRoleKey: string,
    fetchImpl: typeof fetch = boundedFetch,
  ) {
    this.rest = serviceRest(supabaseUrl, serviceRoleKey, fetchImpl);
  }

  async create(gathering: NewGathering): Promise<string> {
    const made = await callRpc<{ id: string }>(
      this.rest,
      "soolgyul_create_gathering_for",
      {
        p_user_id: gathering.userId,
        p_name: gathering.name,
        p_meet_on: gathering.meetOn,
        p_category_key: gathering.kind,
        p_budget_key: gathering.budgetKey,
        p_style_key: gathering.styleKey,
        p_open_days: OPEN_DAYS_WITHOUT_DATE,
      },
    );
    return made.id;
  }

  private async one(filter: string): Promise<Gathering | null> {
    const rows = await this.rest<Row[]>(
      `drink_gatherings?${filter}&select=${GATHERING}&limit=1`,
    );
    return rows[0] ? gatheringOf(rows[0]) : null;
  }

  byId(id: string) {
    return this.one(`id=eq.${encodeURIComponent(id)}`);
  }

  byToken(token: string) {
    return this.one(`invite_token=eq.${encodeURIComponent(token)}`);
  }

  async ofUser(userId: string): Promise<Gathering[]> {
    const seats = await this.rest<Row[]>(
      `drink_gathering_members?user_id=eq.${encodeURIComponent(userId)}` +
        "&select=gathering_id&order=joined_at.desc&limit=30",
    );
    if (!seats.length) return [];
    const list = seats.map((seat) =>
      encodeURIComponent(String(seat.gathering_id))
    )
      .join(",");
    const rows = await this.rest<Row[]>(
      `drink_gatherings?id=in.(${list})&select=${GATHERING}` +
        "&order=created_at.desc",
    );
    return rows.map(gatheringOf);
  }

  join(
    invitation: { token: string } | { code: string },
    as: JoinAs,
  ): Promise<JoinAnswer> {
    const member = "userId" in as ? as : null;
    const guest = "userId" in as ? null : as;
    return callRpc<JoinAnswer>(this.rest, "soolgyul_join_gathering", {
      p_token: "token" in invitation ? invitation.token : null,
      p_code: "code" in invitation ? invitation.code : null,
      p_user_id: member?.userId ?? null,
      p_guest_name: guest?.guestName ?? null,
      p_guest_key_hash: guest?.keyHash ?? null,
      p_take_member_id: member?.takeSeatId ?? null,
      p_as_new: member?.asNew ?? false,
      p_max_people: MAX_PEOPLE,
      p_wrong_codes: WRONG_CODES_ALLOWED,
      p_wrong_window_minutes: WRONG_CODE_WINDOW_MINUTES,
    });
  }

  async setPicks(
    seatId: string,
    picks: { liked: string[]; minded: string[]; direction: string | null },
  ): Promise<void> {
    await this.rest(
      `drink_gathering_members?id=eq.${encodeURIComponent(seatId)}`,
      {
        method: "PATCH",
        headers: { Prefer: "return=minimal" },
        body: JSON.stringify({
          liked_item_ids: picks.liked,
          minded_item_ids: picks.minded,
          taste_direction: picks.direction,
        }),
      },
    );
  }

  async removeSeat(seatId: string): Promise<void> {
    await this.rest(
      `drink_gathering_members?id=eq.${encodeURIComponent(seatId)}`,
      { method: "DELETE", headers: { Prefer: "return=minimal" } },
    );
  }

  async blockedBy(
    userId: string,
  ): Promise<{ users: string[]; seats: string[] }> {
    const rows = await this.rest<Row[]>(
      `user_blocks?user_id=eq.${encodeURIComponent(userId)}` +
        "&select=blocked_user_id,blocked_member_id",
    );
    return {
      users: rows.flatMap((row) => text(row.blocked_user_id) ?? []),
      seats: rows.flatMap((row) => text(row.blocked_member_id) ?? []),
    };
  }

  async block(userId: string, seat: Seat): Promise<void> {
    try {
      await this.rest("user_blocks", {
        method: "POST",
        headers: { Prefer: "return=minimal" },
        body: JSON.stringify(
          seat.userId
            ? { user_id: userId, blocked_user_id: seat.userId }
            : { user_id: userId, blocked_member_id: seat.id },
        ),
      });
    } catch (error) {
      // Blocking twice is the same as once.
      if (!(error instanceof DatabaseError && error.code === "23505")) {
        throw error;
      }
    }
  }

  async report(
    gatheringId: string,
    reporterUserId: string | null,
    seat: Seat,
    name: string,
  ): Promise<void> {
    await this.rest("drink_gathering_reports", {
      method: "POST",
      headers: { Prefer: "return=minimal" },
      body: JSON.stringify({
        gathering_id: gatheringId,
        reporter_user_id: reporterUserId,
        reported_user_id: seat.userId,
        reported_name: name,
      }),
    });
  }

  async lineup(kind: GatheringKind): Promise<Drink[]> {
    const lineup = await callRpc<{ drinks: Drink[] } | null>(
      this.rest,
      "soolgyul_get_home_lineup_for",
      { p_key: LINEUP_OF[kind] },
    );
    return lineup?.drinks ?? [];
  }

  async standIns(kind: GatheringKind): Promise<StandIn[]> {
    const rows = await this.rest<Row[]>(
      `drink_gathering_stand_ins?category_key=eq.${kind}` +
        "&select=direction_key,label,hint,alcohol_item_ids&order=sort_order",
    );
    return rows.map((row) => ({
      key: String(row.direction_key),
      label: String(row.label),
      hint: String(row.hint),
      drinkIds: ids(row.alcohol_item_ids),
    }));
  }

  candidates(
    kind: GatheringKind,
    styleKey: string | null,
    priceFrom: number | null,
    priceTo: number | null,
  ): Promise<CandidateRow[]> {
    return callRpc<CandidateRow[]>(this.rest, "soolgyul_gathering_candidates", {
      p_category_key: kind,
      p_style_key: styleKey,
      p_price_from: priceFrom,
      p_price_to: priceTo,
      p_limit: CANDIDATES_JUDGED,
    });
  }

  async drinks(drinkIds: readonly string[]): Promise<Drink[]> {
    if (!drinkIds.length) return [];
    return await callRpc<Drink[] | null>(
      this.rest,
      "soolgyul_gathering_drinks",
      {
        p_ids: drinkIds,
      },
    ) ?? [];
  }
}
