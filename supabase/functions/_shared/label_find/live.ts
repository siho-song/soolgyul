// The label find's live parts, from the function's environment: the catalog
// it searches and the model's check of the bottle's photo.
import { serviceRoleEnv } from "../supabase.ts";
import { SupabaseLabelCandidateRepository } from "../label_pick/candidates.ts";
import { AnthropicLabelJudge } from "../label_pick/judge.ts";
import { SupabaseLabelCatalog } from "./catalog.ts";
import type { PhotoCheck } from "./find.ts";
import type { LabelCatalog } from "./line_search.ts";
import { photoCheckOf } from "./service.ts";
import { AnthropicLabelReader } from "../label_read/reader.ts";
import { type UnfoundLabel, unfoundLabelOf } from "../label_read/service.ts";
import { SupabaseLabelReadStore } from "../label_read/store.ts";

export function labelCatalogFromEnv(): LabelCatalog {
  const { url, key } = serviceRoleEnv();
  return new SupabaseLabelCatalog(url, key);
}

/** The model's check; `null` when the function has no key for it, and the label match's answer stands. */
export function photoCheckFromEnv(): PhotoCheck | null {
  const key = Deno.env.get("ANTHROPIC_API_KEY") ?? "";
  if (!key) return null;
  const { url, key: serviceKey } = serviceRoleEnv();
  return photoCheckOf(
    new SupabaseLabelCandidateRepository(url, serviceKey),
    new AnthropicLabelJudge(key),
  );
}

/** The reading of a label the search did not find; `null` without a key, and the bottle stays 준비 중. */
export function unfoundLabelFromEnv(): UnfoundLabel | null {
  const key = Deno.env.get("ANTHROPIC_API_KEY") ?? "";
  if (!key) return null;
  const { url, key: serviceKey } = serviceRoleEnv();
  return unfoundLabelOf(
    new AnthropicLabelReader(key),
    new SupabaseLabelReadStore(url, serviceKey),
  );
}
