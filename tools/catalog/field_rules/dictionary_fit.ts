// Check only links the current reader can actually use.
import { regionalStyleOfWine } from "../../../supabase/functions/_shared/record_reading/dictionary/wine_label.ts";
import { familiesOfBottle } from "../../../supabase/functions/_shared/record_reading/facts/kind_place.ts";
import { catalogProduct } from "../../../supabase/functions/_shared/record_reading/record/record_builder.ts";

type Input = {
  tags: string[];
  wines: [string, string | null, string, string, string][];
};

if (import.meta.main) {
  const { tags, wines }: Input = await new Response(Deno.stdin.readable).json();
  const unused: string[] = [];
  const aroma_checks: Record<string, string[]> = Object.create(null);
  for (const tag of tags) {
    const families = familiesOfBottle([tag]);
    const product = catalogProduct({}, { aroma_tags: [tag] });
    if (!families.size && !product.descriptors?.length) unused.push(tag);
    if (families.size > 1) {
      aroma_checks[tag] = [
        `향 한 개가 여러 근거로 집계될 수 있음 (${[...families].join(", ")})`,
      ];
    }
  }

  const styles: [string, string][] = [];
  for (const [id, , region_key, kind_key, name] of wines) {
    const style = regionalStyleOfWine({ region_key, kind_key, name });
    if (style) styles.push([id, style]);
  }
  console.log(JSON.stringify({ unused, styles, aroma_checks }));
}
