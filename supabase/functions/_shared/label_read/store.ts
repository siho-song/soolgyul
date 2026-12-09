// Where a label reading is kept: the photo in the private bucket under
// label-reads/, the reading and the drink it settles in the database
// (soolgyul_keep_label_read), which answers the drink to show.
import {
  callRpc,
  type ServiceRest,
  serviceRest,
} from "../database/service_rest.ts";
import { boundedFetch, serviceRoleHeaders } from "../supabase.ts";
import type { Drink } from "../contract/api.g.ts";
import type { LabelReading } from "./reader.ts";
import type { TemporaryDrink } from "./temporary_drink.ts";

export interface LabelReadStore {
  /** Stores [photo] (a base64 JPEG) and answers its path, or null when it could not be stored. */
  savePhoto(photo: string): Promise<string | null>;
  /** Removes a stored photo no reading points to. */
  deletePhoto(path: string): Promise<void>;
  /** Keeps the reading (or why there is none); the drink to show for it, or null. */
  keep(
    lines: readonly string[],
    reading: LabelReading | { unread: string | null },
    photoPath: string | null,
    drink: TemporaryDrink | null,
  ): Promise<Drink | null>;
}

const BUCKET = "soolgyul-private";

export class SupabaseLabelReadStore implements LabelReadStore {
  private readonly rest: ServiceRest;

  constructor(
    private readonly url: string,
    private readonly key: string,
    private readonly fetcher: typeof fetch = boundedFetch,
  ) {
    this.rest = serviceRest(url, key, fetcher);
  }

  async savePhoto(photo: string): Promise<string | null> {
    const path = `label-reads/${crypto.randomUUID()}.jpg`;
    try {
      const bytes = Uint8Array.from(atob(photo), (c) => c.charCodeAt(0));
      const response = await this.fetcher(
        `${this.url}/storage/v1/object/${BUCKET}/${path}`,
        {
          method: "POST",
          headers: {
            ...serviceRoleHeaders(this.key),
            "Content-Type": "image/jpeg",
          },
          body: bytes,
        },
      );
      await response.body?.cancel();
      return response.ok ? path : null;
    } catch {
      return null;
    }
  }

  async deletePhoto(path: string): Promise<void> {
    const response = await this.fetcher(
      `${this.url}/storage/v1/object/${BUCKET}`,
      {
        method: "DELETE",
        headers: serviceRoleHeaders(this.key),
        body: JSON.stringify({ prefixes: [path] }),
      },
    );
    await response.body?.cancel();
  }

  keep(
    lines: readonly string[],
    reading: LabelReading | { unread: string | null },
    photoPath: string | null,
    drink: TemporaryDrink | null,
  ): Promise<Drink | null> {
    return callRpc<Drink | null>(this.rest, "soolgyul_keep_label_read", {
      p_lines: lines,
      p_reading: reading,
      p_photo_path: photoPath,
      p_drink: drink,
    });
  }
}
