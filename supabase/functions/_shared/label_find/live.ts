// The label find's live parts, from the function's environment: the catalog
// it searches and the model's check of the bottle's photo.
import { serviceRoleEnv } from "../supabase.ts";
import { SupabaseLabelCandidateRepository } from "../label_pick/candidates.ts";
import { AnthropicLabelJudge } from "../label_pick/judge.ts";
import { SupabaseLabelCatalog } from "./catalog.ts";
import type { PhotoCheck } from "./find.ts";
import type { LabelCatalog } from "./line_search.ts";
import { photoCheckOf } from "./service.ts";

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
