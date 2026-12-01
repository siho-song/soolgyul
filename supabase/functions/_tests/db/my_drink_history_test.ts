import { PGlite } from "npm:@electric-sql/pglite@0.3.14";
import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asUser } from "../helpers/db_session.ts";
import { same } from "../helpers/assert.ts";

// The 취향 tab reads the owner's records through the contract's
// getMyDrinkHistory: oldest first, other people's records left out, with the
// card to open, its one line, the 핵심 요약 tags and the photo URL. Home and
// 기록하기 count the same records through getMyRecordSummary.

const OWNER = "a0000000-0000-4000-8000-000000000051";
const STRANGER = "a0000000-0000-4000-8000-000000000052";
const CATEGORY = "c0000000-0000-4000-8000-000000000001";
const ITEM = "b0000000-0000-4000-8000-000000000001";

let seq = 0;
async function record(
  db: PGlite,
  user: string,
  createdAt: string,
  options: { note?: string; brief?: boolean } = {},
): Promise<string> {
  seq += 1;
  const id = String(seq).padStart(12, "0");
  const recordId = `d0000000-0000-4000-8000-${id}`;
  const resultId = `e0000000-0000-4000-8000-${id}`;
  await db.query(
    `insert into public.drink_records
       (id, user_id, alcohol_item_id, questionnaire_version, created_at)
     values ($1, $2, $3, 'sensory-questionnaire-v2', $4::timestamptz)`,
    [recordId, user, ITEM, createdAt],
  );
  if (options.note) {
    await db.query(
      "insert into public.tasting_notes (drink_record_id, one_line_note) values ($1, $2)",
      [recordId, options.note],
    );
  }
  await db.query(
    `insert into public.taste_cards (id, drink_record_id, snapshot_id, snapshot_ref, lifecycle,
       canonical_schema_version, semantic_snapshot, rendered_snapshot)
     values ($1, $2, gen_random_uuid(), $3, 'final', 'test', '{}'::jsonb, $4::jsonb)`,
    [
      resultId,
      recordId,
      id.padStart(64, "f"),
      JSON.stringify({
        bite: {
          tags: [{ label: "산뜻함", kind: "liked" }, {
            label: "",
            kind: "liked",
          }],
          summary: "**산뜻함**이 마음에 쏙 들었어요.",
          // A card made before the brief was written has no such key.
          ...(options.brief ? { brief: "산뜻함이 마음에 쏙 들었어요." } : {}),
        },
      }),
    ],
  );
  return resultId;
}

type Entry = {
  card_id: string;
  name: string;
  photo_url: string | null;
  category_key: string;
  category_label: string;
  one_line: string | null;
  memo: string | null;
  purchase_place: string | null;
  tags: { label: string; kind: string }[];
};

Deno.test("the history lists the owner's records with a card, and the summary counts the same", async () => {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at) values
      ('${OWNER}', 'owner@example.test', '{"provider":"kakao"}', now()),
      ('${STRANGER}', 'stranger@example.test', '{"provider":"kakao"}', now());
    insert into public.alcohol_categories (id, category_key, name_ko, sort_order)
      values ('${CATEGORY}', 'wine', '와인', 1);
    insert into public.alcohol_items (id, name_ko, alcohol_category_id, publish_status, published_at)
      values ('${ITEM}', '샤토 테스트', '${CATEGORY}', 'published', now());
    insert into public.catalog_media_assets (alcohol_item_id, media_path, publish_status, published_at)
      values ('${ITEM}', 'wine/${ITEM}.webp', 'published', now());
  `);
  const second = await record(db, OWNER, "2026-06-20T12:00:00Z");
  const first = await record(db, OWNER, "2026-06-03T12:00:00Z", {
    note: "부드러웠어요",
    brief: true,
  });
  const july = await record(db, OWNER, "2026-07-01T12:00:00Z");
  await record(db, STRANGER, "2026-06-05T12:00:00Z");
  // A place an earlier app stored by key reads in words.
  await db.query(
    `insert into public.tasting_notes (drink_record_id, purchase_place, purchase_price_won)
     values ((select drink_record_id from public.taste_cards where id = $1), 'duty_free_abroad', 38000)`,
    [second],
  );

  const history = async (from: string | null, to: string | null) =>
    (await db.query<{ result: Entry[] }>(
      "select public.soolgyul_get_my_drink_history($1, $2) as result",
      [from, to],
    )).rows[0].result;

  await asUser(db, OWNER, async () => {
    const june = await history("2026-06-01T00:00:00Z", "2026-07-01T00:00:00Z");
    same(
      june.map((entry) => ({
        card_id: entry.card_id,
        name: entry.name,
        category_key: entry.category_key,
        category_label: entry.category_label,
        one_line: entry.one_line,
        memo: entry.memo,
        purchase_place: entry.purchase_place,
        tags: entry.tags,
      })),
      [
        {
          card_id: first,
          name: "샤토 테스트",
          category_key: "wine",
          category_label: "와인",
          one_line: "산뜻함이 마음에 쏙 들었어요.",
          memo: "부드러웠어요",
          purchase_place: null,
          tags: [{ kind: "liked", label: "산뜻함" }],
        },
        {
          card_id: second,
          name: "샤토 테스트",
          category_key: "wine",
          category_label: "와인",
          // A card made before the brief shows its summary without marks.
          one_line: "산뜻함이 마음에 쏙 들었어요.",
          memo: null,
          purchase_place: "면세·해외",
          tags: [{ kind: "liked", label: "산뜻함" }],
        },
      ],
      "june",
    );
    // Each entry carries the product photo's URL, relative to the server.
    const photo =
      `/storage/v1/object/public/alcohol-product-images/wine/${ITEM}.webp`;
    same(june.map((entry) => entry.photo_url), [photo, photo], "photos");
    // Without a span it is every record, oldest first.
    same(
      (await history(null, null)).map((entry) => entry.card_id),
      [first, second, july],
      "everything",
    );
    const summary = await db.query<{ result: unknown }>(
      "select public.soolgyul_get_my_record_summary() as result",
    );
    same(
      summary.rows[0].result,
      { card_count: 3, latest_recorded_at: "2026-07-01T12:00:00+00:00" },
      "summary",
    );
    // The tables themselves are not the app's to read.
    for (const table of ["drink_records", "taste_cards"]) {
      const refused = await db.query(`select 1 from public.${table}`).then(
        () => "read",
        (error) => String(error),
      );
      if (!refused.includes("permission denied")) {
        throw new Error(`${table} was readable: ${refused}`);
      }
    }
  });

  await asUser(db, STRANGER, async () => {
    same((await history(null, null)).length, 1, "a stranger sees their own");
  });
  await db.close();
});
