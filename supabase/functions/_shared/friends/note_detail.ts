/**
 * What a friend felt of a bottle, in words, for the feed, the note's page and
 * a share link: the senses answered, the aromas, the look, the serving, the
 * stars, the pairing, the year and a few facts of the drink, as the tasting
 * note names them. The card's hashtags are not sent: they say what the friend
 * minded, which is theirs.
 * The server makes every word; the app only shows them. A term the app may
 * open the dictionary's help for (an aroma, a fact of the bottle) comes with it; the drink
 * kind is the drink's own. The price, the place bought, when, who they drank
 * with and where are not read at all (the store reads only the columns named
 * in store.ts); the sheet's entries carry them as null.
 */
import type {
  Drink,
  FriendNote,
  NoteAppearance,
  NoteAroma,
  NoteFact,
  NoteLevel,
  NoteOrigin,
  NoteServing,
  NoteSheet,
  TasteCardTerm,
  TasteCardView,
  TasteFitFact,
} from "../contract/api.g.ts";
import {
  aromaName,
  senseChoiceByKey,
} from "../record_reading/dictionary/aromas.ts";
import {
  drinkOfKind,
  plainName,
  regionByKey,
  regionsUpFrom,
  type Term,
  termByKey,
  termKey,
} from "../record_reading/dictionary/dictionary.ts";
import { productFacts } from "../taste_fit/facts.ts";
import { termHelp } from "../record_reading/dictionary/term_help.ts";
import { GAUGE_AXIS_NAMES } from "../record_reading/dictionary/gauges.ts";
import type { RecordReading } from "../record_reading/read_record.ts";
import { gaugeSheet } from "../record_reading/record/questionnaire.ts";
import {
  AGE_VALUE,
  FACT_LABEL,
  SERVING,
} from "../taste_card/summary/note_words.ts";
import {
  lookGroups,
  sheetOfKind,
  withLookChosen,
} from "../taste_card/summary/note.ts";
import {
  withAromaKeys,
  withNoteWords,
} from "../taste_card/summary/note_redraw.ts";
import type { SharedTastingNote, StoredCardNote } from "./store.ts";

/** The detail fields of a friend's note, all optional on the wire. */
export type NoteDetail = Pick<
  FriendNote,
  | "rating"
  | "pairing"
  | "levels"
  | "aromas"
  | "appearance"
  | "serving"
  | "vintage"
  | "facts"
  | "origin"
  | "place"
  | "place_short"
  | "sheet"
>;

/** What a record's detail is made from; each part may be missing. */
export type NoteSources = {
  reading: RecordReading | null;
  written: SharedTastingNote | undefined;
  /** The record's stored card; without it the note has no sheet. */
  card?: StoredCardNote;
  /** The record's one-line note (총평), which the sheet writes as the memo. */
  memo?: string | null;
};

const WINE_CATEGORIES = new Set(["red_wine", "white_wine", "sparkling_wine"]);

export function noteDetail(
  drink: Drink,
  { reading, written, card, memo }: NoteSources,
): NoteDetail {
  // The help of a place reads as the drink's own kind tells it.
  const kind = drinkOfKind(drink.style_key ?? "");
  const sheet = card && noteSheet(card, written, memo ?? null, kind, drink);
  return {
    rating: written?.rating ?? null,
    pairing: written?.pairing ?? null,
    levels: levelsOf(reading),
    aromas: aromasOf(written, kind),
    appearance: appearanceOf(reading, written),
    serving: servingOf(reading, written),
    vintage: WINE_CATEGORIES.has(drink.category)
      ? written?.vintage_year ? `${written.vintage_year}` : "NV"
      : null,
    ...factsAndOrigin(drink, reading),
    ...(sheet ? { sheet } : {}),
  };
}

/**
 * What the 테이스팅 노트 sheet draws: the stored card's own note, served as
 * the card serves it (the words of its redraw, every aroma keyed, the look
 * the friend chose marked), and what the friend wrote. The price, where it
 * was bought, when and who they drank with and where are null: they are not
 * read at all.
 */
function noteSheet(
  { note, engine_version }: StoredCardNote,
  written: SharedTastingNote | undefined,
  memo: string | null,
  kind: string | null,
  drink: Pick<Drink, "name" | "name_en">,
): NoteSheet {
  const look = {
    ...(written?.appearance ? { appearance: written.appearance } : {}),
    ...(written?.appearance_texture
      ? { appearance_texture: written.appearance_texture }
      : {}),
  };
  const served = withAromaKeys(
    withNoteWords(
      // Only the note and the engine that wrote it are read from the view.
      { note, metadata: { engine_version } } as unknown as TasteCardView,
    ),
  ).note ?? note;
  return {
    note: withoutStatedAge(withLookChosen(served, look), drink),
    entries: {
      appearance: written?.appearance ?? null,
      appearance_texture: written?.appearance_texture ?? null,
      serving: written?.serving ?? [],
      pairing: written?.pairing ?? null,
      companion_place: null,
      rating: written?.rating ?? null,
      purchased_on: null,
      price_won: null,
      purchase_place: null,
      memo,
      vintage_year: written?.vintage_year ?? null,
      palate_aromas: written?.palate_aromas ?? [],
      finish_aromas: written?.finish_aromas ?? [],
    },
    palate_aromas: aromaList(written?.palate_aromas ?? [], kind),
    finish_aromas: aromaList(written?.finish_aromas ?? [], kind),
  };
}

/**
 * The note without its 숙성 row when the drink's name already says those
 * years ("탈리스커 10년" over "숙성 10년").
 */
function withoutStatedAge<
  T extends { facts?: { label: string; value: string }[] },
>(
  note: T,
  drink: Pick<Drink, "name" | "name_en">,
): T {
  if (!note.facts) return note;
  const facts = note.facts.filter(({ label, value }) => {
    const years = label === FACT_LABEL.age ? /^(\d+)년$/.exec(value) : null;
    return !(years && nameStatesAge(drink, Number(years[1])));
  });
  return facts.length === note.facts.length ? note : { ...note, facts };
}

/**
 * What the dictionary's help says of [term], shaped as the card's own term
 * (TasteCardTerm) with [word] as the word shown; none where the dictionary
 * holds no help text for it.
 */
function helpOf(
  term: Term | null,
  word: string,
  kind: string | null,
): TasteCardTerm | undefined {
  const help = termHelp(term, kind);
  return help ? { word, ...help } : undefined;
}

/** The dictionary's name of a questionnaire gauge's axis (tannin is astringency there). */
const DICTIONARY_AXIS: ReadonlyMap<string, string> = new Map(
  GAUGE_AXIS_NAMES.map(({ axis, catalog }) => [axis, catalog]),
);

/** The senses answered, in the questionnaire's order, each as its name and the chosen step's word. */
function levelsOf(reading: RecordReading | null): NoteLevel[] {
  if (!reading) return [];
  const { category, style_key } = reading.bottle;
  const sheet = gaugeSheet(category, style_key);
  return [...sheet.palate, ...sheet.finish].flatMap((row) => {
    const answered = reading.answers.gauges.find((g) => g.axis === row.axis);
    // A step never asked (the first questionnaire) says nothing.
    const value = answered && !answered.stepless
      ? row.terms[answered.level - 1]
      : undefined;
    if (!value) return [];
    const axis = DICTIONARY_AXIS.get(row.axis) ?? row.axis;
    return [{
      key: `axis:${axis}`,
      label: row.label,
      value,
      level: answered!.level,
      ...(row.ends ? { ends: [row.ends[0], row.ends[1]] } : {}),
    }];
  });
}

/** The dictionary row of an aroma word the questionnaire offers (a few are textures). */
function aromaTerm(key: string): Term | null {
  return ["aroma", "aroma_family", "texture"].map((type) =>
    termByKey(type, key)
  ).find((found) => found) ?? null;
}

function aromasOf(
  written: SharedTastingNote | undefined,
  kind: string | null,
): NoteAroma[] {
  return aromaList([
    ...(written?.palate_aromas ?? []),
    ...(written?.finish_aromas ?? []),
  ], kind);
}

/** The aromas of [keys] in words, each once, with the dictionary's help where it has some. */
function aromaList(keys: readonly string[], kind: string | null): NoteAroma[] {
  const aromas = new Map<string, NoteAroma>();
  for (const key of keys) {
    const label = senseChoiceByKey(key)?.label ?? aromaName(key);
    if (!label || aromas.has(label)) continue;
    const term = aromaTerm(key);
    const help = helpOf(term, label, kind);
    aromas.set(label, {
      key: term ? termKey(term) : `aroma:${key}`,
      label,
      ...(help ? { help } : {}),
    });
  }
  return [...aromas.values()];
}

function appearanceOf(
  reading: RecordReading | null,
  written: SharedTastingNote | undefined,
): NoteAppearance {
  const look: NoteAppearance = {};
  if (!reading || !written) return look;
  const groups = lookGroups(reading.bottle.category, reading.bottle.style_key);
  const optionOf = (key: "appearance" | "appearance_texture") =>
    groups.find((group) => group.key === key)?.options.find((option) =>
      option.key === written[key]
    );
  // The drawing is the option's own, as the tasting note draws it: a colour
  // by its swatch, a texture by its small glass.
  const color = optionOf("appearance");
  const texture = optionOf("appearance_texture");
  if (color) {
    look.color = color.label;
    look.color_key = color.key;
    if (color.swatch) look.color_swatch = color.swatch;
  }
  if (texture) {
    look.texture = texture.label;
    look.texture_key = texture.key;
    if (texture.icon) look.texture_icon = texture.icon;
  }
  return look;
}

function servingOf(
  reading: RecordReading | null,
  written: SharedTastingNote | undefined,
): NoteServing[] {
  if (!reading || !written?.serving.length) return [];
  const sheet = sheetOfKind(reading.bottle.category, reading.bottle.style_key);
  const choices = SERVING[sheet]?.choices ?? [];
  return written.serving.flatMap((key) => {
    const choice = choices.find(([known]) => known === key);
    return choice ? [{ key: choice[0], label: choice[2] }] : [];
  });
}

/** The name each kind of fact goes by: the labels of the 맞는 술 detail screen's fact chips. */
const FACT_NAME: Readonly<Record<TasteFitFact["kind"], string>> = {
  producer: FACT_LABEL.producer,
  grape: FACT_LABEL.grape,
  region: FACT_LABEL.region,
  process: "제조·숙성",
};

/** A whisky's stated age is a fact of its own, apart from the casks and methods. */
const AGE_NAME = "숙성 연수";

/**
 * Whether the drink's name already says its age in years ("탈리스커 10년",
 * "Talisker 10 Year Old", "10YO"); another number does not count.
 */
export function nameStatesAge(
  drink: Pick<Drink, "name" | "name_en">,
  years: number,
): boolean {
  const stated = new RegExp(
    `(?<![\\d.])${years}\\s*(?:년|years?\\b|yrs?\\b|yo\\b|y\\.o)`,
    "i",
  );
  return [drink.name, drink.name_en].some((name) =>
    !!name && stated.test(name)
  );
}

/** The maker's name in the head row, by the drink: a whisky is made in a distillery, a sake in a brewery. */
function makerLabel(drink: Drink): string {
  switch (drink.category_key) {
    case "whisky":
      return "증류소";
    case "sake":
      return "양조장";
    case "korean_traditional":
      // Only a distilled soju comes out of a still; every other is brewed.
      return drink.style_key === "distilled_soju" ? "증류소" : "양조장";
    default:
      return FACT_LABEL.producer;
  }
}

/** Whether the head row is the maker (a spirit, a sake, a traditional drink) rather than the place (a wine). */
const headIsMaker = (drink: Drink) => drink.category_key !== "wine";

/**
 * The place as the catalog tells it: the country and the most specific region
 * ("프랑스 꼬뜨 드 뉘"), whichever of the two is known. The region is the
 * drink's own, else the dictionary's name of the bottle's place.
 */
export function placeOf(drink: Drink, dictionaryName: string | undefined) {
  const country = regionByKey(drink.country_code?.toLowerCase())?.names.ko;
  const own = drink.region?.split(">").pop()?.replace(/\s*\([^)]*\)/g, "")
    .trim();
  const region = own || (dictionaryName ? plainName(dictionaryName) : null);
  const parts = [country, region].filter((part): part is string => !!part);
  return parts.length ? [...new Set(parts)].join(" ") : null;
}

/**
 * The place for a feed card, two levels: the country and the region one step
 * under it ("프랑스 부르고뉴"), whichever of the two is known. The region is
 * the highest place under the country in the dictionary's chain of the
 * bottle's place, else the first place of the drink's own region line.
 */
export function placeShortOf(drink: Drink, regionKey: string | null) {
  const country = regionByKey(drink.country_code?.toLowerCase())?.names.ko;
  const top = regionsUpFrom(regionKey).filter((term) => term.parent).at(-1)
    ?.names.ko;
  const own = drink.region?.split(">").map((part) => part.trim()).find((part) =>
    part && part !== country
  );
  const region = top ?? own;
  const parts = [country, region ? plainName(region) : null].filter((
    part,
  ): part is string => !!part);
  return parts.length ? [...new Set(parts)].join(" ") : null;
}

/** A fact of the bottle as a row, with the dictionary's help where it has some. */
function factRow(
  fact: TasteFitFact,
  label: string,
  value = fact.label,
): NoteFact {
  return {
    label,
    value,
    ...(fact.description
      ? {
        help: {
          word: value,
          label: fact.label,
          kind: FACT_KIND[fact.kind],
          description: fact.description,
          ...(fact.key ? { key: fact.key } : {}),
        },
      }
      : {}),
  };
}

/** What each kind of fact is, as the help balloon names it (TasteCardTerm.kind). */
const FACT_KIND: Readonly<Record<TasteFitFact["kind"], string>> = {
  producer: "생산자",
  grape: "품종",
  region: "산지",
  process: "제조·숙성",
};

/**
 * The bottle's head row and its other facts as the 맞는 술 detail screen shows
 * them (생산자, 품종, 산지, 제조·숙성), each with the dictionary's help where it
 * has one; nothing the catalog does not state. The head row (the maker of a
 * spirit, a sake or a traditional drink; the place of a wine, the other where
 * the first is not known) is not repeated among the facts. A whisky's stated
 * age is a plain fact of its own.
 */
function factsAndOrigin(
  drink: Drink,
  reading: RecordReading | null,
): Pick<NoteDetail, "facts" | "origin" | "place" | "place_short"> {
  const bottle = reading?.bottle;
  const isWine = WINE_CATEGORIES.has(drink.category);
  const found = bottle
    ? productFacts({
      producer: bottle.producer,
      producerKey: bottle.producer_key,
      grapeVarietyKeys: isWine ? bottle.grapes : [],
      ...(isWine ? { wine: bottle.wine, grapeLabels: bottle.grapeLabels } : {}),
      styleKey: bottle.style_key,
      regionKey: bottle.region_key,
      processes: bottle.processes,
    })
    : [];
  const maker = found.find((fact) => fact.kind === "producer");
  const placeFact = found.find((fact) => fact.kind === "region");
  const place = placeOf(drink, placeFact?.label);
  const placeShort = placeShortOf(drink, bottle?.region_key ?? null);
  const makerRow = maker && factRow(maker, makerLabel(drink));
  // The place is the drink's own country and region, with the dictionary's help where the bottle's place has one.
  const placeRow: NoteFact | null = place
    ? placeFact
      ? factRow(placeFact, FACT_NAME.region, place)
      : { label: FACT_NAME.region, value: place }
    : null;
  const [first, second] = headIsMaker(drink)
    ? [makerRow, placeRow]
    : [placeRow, makerRow];
  const head = first ?? second ?? null;
  const rows = (kind: TasteFitFact["kind"]) =>
    found.filter((fact) => fact.kind === kind).map((fact) =>
      factRow(fact, FACT_NAME[kind])
    );
  const facts: NoteFact[] = [
    ...(makerRow && makerRow !== head
      ? [{ ...makerRow, label: FACT_NAME.producer }]
      : []),
    ...rows("grape"),
    ...(placeRow && placeRow !== head ? [placeRow] : []),
    ...rows("process"),
  ];
  if (
    drink.category === "whisky" && bottle?.age_years &&
    !nameStatesAge(drink, bottle.age_years)
  ) {
    facts.push({
      label: AGE_NAME,
      value: AGE_VALUE.replace("{N}", `${bottle.age_years}`),
    });
  }
  const origin: NoteOrigin | undefined = head ?? undefined;
  return {
    facts: reading ? facts : [],
    ...(origin ? { origin } : {}),
    ...(place ? { place } : {}),
    ...(placeShort ? { place_short: placeShort } : {}),
  };
}
