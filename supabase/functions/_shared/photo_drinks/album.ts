// What a photo picked from the album shows: a list of drinks (a shopping
// app's screen, a menu), read as one, or a bottle, found as the camera finds
// one. The phone cannot tell which and sends how the photo reads both ways;
// a list is told by how many lines it reads as.
import type { PhotoDrink, PhotoDrinksTrace } from "./service.ts";

/**
 * The lines the phone's list reader gives at which a photo is read as a list
 * first. On the test photos a bottle read as 12 to 15 lines (one in five as
 * 20 or more), a cart screenshot as 38 to 60 and a menu as 19 to 207. A list
 * taken for a bottle shows one of its drinks at best and a look-alike at
 * worst, so the doubt goes to the list.
 */
export const ALBUM_LIST_LINES = 20;

/** How the photo was read: as a list, as a bottle, or as a list that named nothing and then as a bottle. */
export type AlbumWay = "list" | "bottle" | "list_then_bottle";

export type AlbumFind = {
  /** The catalog drinks the photo shows, each once. */
  drink_ids: string[];
  way: AlbumWay;
  /** How the reading as a list went; `null` when the photo was not read as one. */
  list: PhotoDrinksTrace | null;
};

/**
 * The drinks of an album photo that read as [lineCount] lines. [asList]
 * reads it as a list of drinks. [asBottle] finds the one bottle it shows,
 * `null` for none it is sure of; it is `null` itself when the phone sent no
 * reading of the photo as a bottle, as an app older than that reading does,
 * and the photo is then a list.
 *
 * A photo of many lines is a list. One that names no catalog drink, and at
 * most one drink at all, was a bottle with much print on it, and is found as
 * a bottle. A list of drinks the catalog lacks names several and stays
 * unanswered: found as a bottle it would show a look-alike.
 */
export async function findAlbumDrinks(
  lineCount: number,
  asList: () => Promise<{ drinks: PhotoDrink[]; trace: PhotoDrinksTrace }>,
  asBottle: (() => Promise<string | null>) | null,
): Promise<AlbumFind> {
  const bottle = async (find: () => Promise<string | null>) => {
    const id = await find();
    return id === null ? [] : [id];
  };
  if (asBottle !== null && lineCount < ALBUM_LIST_LINES) {
    return { drink_ids: await bottle(asBottle), way: "bottle", list: null };
  }
  const { drinks, trace } = await asList();
  const ids = [
    ...new Set(drinks.flatMap(({ drink }) => drink ? [drink.id] : [])),
  ];
  if (asBottle === null || ids.length > 0 || trace.listed > 1) {
    return { drink_ids: ids, way: "list", list: trace };
  }
  return {
    drink_ids: await bottle(asBottle),
    way: "list_then_bottle",
    list: trace,
  };
}
