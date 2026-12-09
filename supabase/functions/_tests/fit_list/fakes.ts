// A judgment's list held in memory, and a fit check that judges by a table,
// for the endpoints that add to the list.
import type {
  DiscoveryEvent,
  Drink,
  FitJudgmentSource,
  TasteFitAnswer,
  TasteFitBadge,
} from "../../_shared/contract/api.g.ts";
import type { FitListStore, HeldFitList } from "../../_shared/fit_list/list.ts";
import type { FitJudge } from "../../_shared/taste_fit/service.ts";

export const JUDGMENT = "a0000000-0000-4000-8000-000000000001";

const RANK: Record<TasteFitBadge, number> = {
  star: 0,
  neutral: 1,
  unfamiliar: 2,
  caution: 3,
  no_info: 4,
};

/** The contract's Drink for [id], named after it. */
export function drinkNamed(id: string): Drink {
  return {
    id,
    name: id,
    name_en: null,
    category: "red_wine",
    category_key: "wine",
    style_key: null,
    style_label: "레드 와인",
    abv: 13,
    country_code: "FR",
    region: null,
    photo_url: null,
  };
}

/**
 * Judges each drink by [badges], or guesses it by [guesses]; a drink in
 * neither has no face.
 */
export function judgeBy(
  badges: Record<string, TasteFitBadge>,
  asked: string[][] = [],
  hasCards = true,
  guesses: Record<string, TasteFitBadge> = {},
): FitJudge {
  return (ids): Promise<TasteFitAnswer> => {
    asked.push([...ids]);
    return Promise.resolve({
      has_cards: hasCards,
      no_cards_note: hasCards ? null : "첫 기록을 남기면",
      verdicts: ids.map((id) => {
        const guessed = id in guesses;
        const badge = badges[id] ?? guesses[id] ?? "no_info";
        return {
          drink_id: id,
          badge,
          shown: hasCards && badge !== "no_info" && !guessed,
          guessed,
          rank: RANK[badge],
          headline: badge,
          tags: [],
          sentence: "",
          gauges: [],
          facts: [],
        };
      }),
    });
  };
}

export type Recorded = {
  user: string;
  kind: DiscoveryEvent;
  drink: string | null;
  query: string;
};

/** Lists kept in memory by id, as the database keeps them. */
export class MemoryFitListStore implements FitListStore {
  readonly lists = new Map<
    string,
    {
      user: string;
      source: FitJudgmentSource;
      ids: string[];
      leftOut: boolean;
      revision: number;
    }
  >();
  readonly recorded: Recorded[] = [];

  add(
    userId: string,
    judgmentId: string,
    source: FitJudgmentSource,
    drinkIds: readonly string[],
    leftOut: boolean,
  ): Promise<HeldFitList> {
    const held = this.lists.get(judgmentId);
    if (held && (held.user !== userId || held.source !== source)) {
      return Promise.reject(new Error("judgment_not_found"));
    }
    if (!held && drinkIds.length === 0 && !leftOut) {
      return Promise.resolve({
        judgment_id: judgmentId,
        revision: 0,
        left_out: false,
        drinks: [],
      });
    }
    const list = held ??
      { user: userId, source, ids: [], leftOut: false, revision: 0 };
    for (const id of drinkIds) if (!list.ids.includes(id)) list.ids.push(id);
    list.leftOut ||= leftOut;
    list.revision += 1;
    this.lists.set(judgmentId, list);
    return Promise.resolve(this.view(judgmentId));
  }

  get(userId: string, judgmentId: string): Promise<HeldFitList> {
    const held = this.lists.get(judgmentId);
    if (!held || held.user !== userId) {
      return Promise.reject(new Error("judgment_not_found"));
    }
    return Promise.resolve(this.view(judgmentId));
  }

  record(
    userId: string,
    kind: DiscoveryEvent,
    drinkId: string | null,
    query: string,
  ): Promise<void> {
    this.recorded.push({ user: userId, kind, drink: drinkId, query });
    return Promise.resolve();
  }

  private view(judgmentId: string): HeldFitList {
    const held = this.lists.get(judgmentId)!;
    return {
      judgment_id: judgmentId,
      revision: held.revision,
      left_out: held.leftOut,
      drinks: held.ids.map(drinkNamed),
    };
  }
}
