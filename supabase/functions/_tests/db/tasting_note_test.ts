import { PGlite } from "npm:@electric-sql/pglite@0.3.14";
import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asUser, failsWith } from "../helpers/db_session.ts";

// 테이스팅 노트 is written by the record's owner after the card, through one
// RPC that changes only the fields it is given and answers with the note as
// saved; it is read through another, never from the table. The price stays
// with a record kept without its owner.

const OWNER = "a0000000-0000-4000-8000-000000000051";
const STRANGER = "a0000000-0000-4000-8000-000000000052";
const CATEGORY = "c0000000-0000-4000-8000-000000000001";
const ITEM = "b0000000-0000-4000-8000-000000000001";
const RECORD = "d0000000-0000-4000-8000-000000000051";
const OTHER_RECORD = "d0000000-0000-4000-8000-000000000052";
const MISSING_RECORD = "d0000000-0000-4000-8000-000000000059";
const CARD = "e0000000-0000-4000-8000-000000000051";
const OTHER_CARD = "e0000000-0000-4000-8000-000000000052";

async function seed(db: PGlite) {
  await db.exec(`
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at) values
      ('${OWNER}', 'owner@example.test', '{"provider":"kakao"}', now()),
      ('${STRANGER}', 'stranger@example.test', '{"provider":"kakao"}', now());
    update public.users set birth_date = '1993-04-12' where id = '${OWNER}';
    insert into public.alcohol_categories (id, category_key, name_ko, sort_order)
      values ('${CATEGORY}', 'wine', '와인', 1);
    insert into public.alcohol_items (id, name_ko, alcohol_category_id, publish_status, published_at)
      values ('${ITEM}', '테스트 술', '${CATEGORY}', 'published', now());
    insert into public.drink_records (id, user_id, alcohol_item_id, questionnaire_version)
      values
        ('${RECORD}', '${OWNER}', '${ITEM}', 'sensory-questionnaire-v2'),
        ('${OTHER_RECORD}', '${OWNER}', '${ITEM}', 'sensory-questionnaire-v2');
    insert into public.taste_cards (id, drink_record_id, snapshot_id, snapshot_ref, lifecycle,
        canonical_schema_version, semantic_snapshot, rendered_snapshot)
      values
        ('${CARD}', '${RECORD}', gen_random_uuid(), repeat('a', 64), 'final',
          'test', '{}'::jsonb, '{}'::jsonb),
        ('${OTHER_CARD}', '${OTHER_RECORD}', gen_random_uuid(), repeat('b', 64), 'final',
          'test', '{}'::jsonb, '{}'::jsonb);
  `);
}

const save = (db: PGlite, record: string, note: unknown) =>
  db.query("select public.soolgyul_save_my_tasting_note($1, $2::jsonb)", [
    record,
    JSON.stringify(note),
  ]);

const read = async (db: PGlite, record: string) =>
  (await db.query<{ note: Record<string, unknown> }>(
    "select public.soolgyul_get_my_tasting_note($1) as note",
    [record],
  )).rows[0].note;

/** The stored row, read as the database owner whatever role is set. */
async function note(db: PGlite, record = RECORD) {
  const role = (await db.query<{ role: string }>("select current_user as role"))
    .rows[0].role;
  await db.exec("reset role;");
  const { rows } = await db.query<Record<string, unknown>>(
    `select purchase_price_won, purchase_price_unit, purchase_place, appearance,
       appearance_texture, serving, aroma_memo, palate_memo, finish_memo,
       one_line_note
     from public.tasting_notes where drink_record_id = $1`,
    [record],
  );
  if (role !== "postgres") await db.exec(`set role ${role};`);
  return rows[0] ?? null;
}

function expectNote(actual: unknown, expected: unknown, label: string) {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw new Error(`${label}: ${JSON.stringify(actual)}`);
  }
}

const EMPTY = {
  purchase_price_won: null,
  purchase_price_unit: null,
  purchase_place: null,
  appearance: null,
  appearance_texture: null,
  serving: null,
  aroma_memo: null,
  palate_memo: null,
  finish_memo: null,
  one_line_note: null,
};

Deno.test("tasting note", async (t) => {
  const db = await createSupabaseLikeDatabase();
  await seed(db);

  await t.step(
    "only the fields given change, and a null clears one",
    async () => {
      await asUser(db, OWNER, async () => {
        await save(db, RECORD, {
          price_won: 38000,
          purchase_place: "smart_order_shop",
        });
        // An older app stored a unit with the price.
        await db.exec("reset role;");
        await db.exec(
          `update public.tasting_notes set purchase_price_unit = 'bottle'
           where drink_record_id = '${RECORD}'`,
        );
        await db.exec("set role authenticated;");
        expectNote(await note(db), {
          ...EMPTY,
          purchase_price_won: 38000,
          purchase_price_unit: "bottle",
          purchase_place: "smart_order_shop",
        }, "price and place");
        await save(db, RECORD, {
          appearance: "ruby",
          appearance_texture: "heavy",
          aroma_memo: "  잘 익은 자두  ",
        });
        await save(db, RECORD, {
          purchase_place: null,
          // One glass drunk two ways; a way named twice is kept once.
          serving: ["neat", "rocks", "neat"],
          palate_memo: " 끝에 쌉쌀함 ",
          finish_memo: "길게 남는다",
          memo: " 지울 메모 ",
        });
        expectNote(await note(db), {
          purchase_price_won: 38000,
          purchase_price_unit: "bottle",
          purchase_place: null,
          appearance: "ruby",
          appearance_texture: "heavy",
          serving: ["neat", "rocks"],
          aroma_memo: "잘 익은 자두",
          palate_memo: "끝에 쌉쌀함",
          finish_memo: "길게 남는다",
          one_line_note: "지울 메모",
        }, "partial saves");
        await failsWith(
          () => save(db, MISSING_RECORD, { serving: ["neat"] }),
          "record_not_found",
        );
      });
    },
  );

  await t.step("a note left with nothing is no row", async () => {
    await asUser(db, OWNER, async () => {
      await save(db, OTHER_RECORD, { serving: ["highball"] });
      await save(db, OTHER_RECORD, { serving: null, aroma_memo: " " });
      expectNote(await note(db, OTHER_RECORD), null, "emptied note");
      // No way at all clears the field as a null does.
      await save(db, OTHER_RECORD, { serving: ["highball"] });
      await save(db, OTHER_RECORD, { serving: [] });
      expectNote(await note(db, OTHER_RECORD), null, "no way left");
      await save(db, OTHER_RECORD, { appearance: null });
      expectNote(await note(db, OTHER_RECORD), null, "nothing saved");
    });
  });

  await t.step(
    "the occasion and a place in words are written alone, cleared alone, and kept in bounds",
    async () => {
      const occasion = async () => {
        await db.exec("reset role;");
        const row = (await db.query<Record<string, unknown>>(
          `select pairing, companion_place, purchased_on::text, rating::text
           from public.tasting_notes where drink_record_id = $1`,
          [OTHER_RECORD],
        )).rows[0] ?? null;
        await db.exec("set role authenticated;");
        return row;
      };
      await asUser(db, OWNER, async () => {
        await save(db, OTHER_RECORD, {
          pairing: " 양갈비 스테이크 ",
          companion_place: "대학 친구 둘과 성수동 와인바",
          purchased_on: "2026-09-01",
          rating: 4.5,
        });
        expectNote(await occasion(), {
          pairing: "양갈비 스테이크",
          companion_place: "대학 친구 둘과 성수동 와인바",
          purchased_on: "2026-09-01",
          rating: "4.5",
        }, "occasion");
        for (
          const bad of [
            { pairing: "가".repeat(101) },
            { purchased_on: "2026-13-40" },
            { purchased_on: "어제" },
            { rating: 0 },
            { rating: 5.5 },
            { rating: 4.3 },
            { rating: "4" },
          ]
        ) {
          await failsWith(() => save(db, OTHER_RECORD, bad), "note_invalid");
        }
        await save(db, OTHER_RECORD, {
          pairing: null,
          companion_place: " ",
          purchased_on: null,
          rating: null,
        });
        expectNote(await occasion(), null, "occasion cleared");
        // 구입처 is the member's words, and a price needs no unit.
        await save(db, OTHER_RECORD, {
          price_won: 89000,
          purchase_place: " 와인샵 ",
        });
        const { purchase_price_won, purchase_price_unit, purchase_place } =
          await note(db, OTHER_RECORD) ?? {};
        expectNote(
          { purchase_price_won, purchase_price_unit, purchase_place },
          {
            purchase_price_won: 89000,
            purchase_price_unit: null,
            purchase_place: "와인샵",
          },
          "price and place in words",
        );
        await save(db, OTHER_RECORD, { price_won: null, purchase_place: null });
        expectNote(await occasion(), null, "price cleared");
      });
    },
  );

  await t.step(
    "the owner reads the note through its function; a stranger neither reads nor writes it",
    async () => {
      await asUser(db, OWNER, async () => {
        const got = await read(db, RECORD);
        if (
          got.price_won !== 38000 || got.appearance !== "ruby" ||
          got.memo !== "지울 메모" || got.purchase_place !== null ||
          JSON.stringify(got.serving) !== JSON.stringify(["neat", "rocks"])
        ) {
          throw new Error(`the owner read ${JSON.stringify(got)}`);
        }
        // A record nothing was written on reads as every field empty.
        const blank = await read(db, OTHER_RECORD);
        if (
          blank.memo !== null || JSON.stringify(blank.serving) !== "[]"
        ) {
          throw new Error(`an empty note read ${JSON.stringify(blank)}`);
        }
        // An old stored place comes back named, and the save answers with it.
        const saved = (await db.query<{ note: Record<string, unknown> }>(
          "select public.soolgyul_save_my_tasting_note($1, $2::jsonb) as note",
          [
            OTHER_RECORD,
            JSON.stringify({ purchase_place: "duty_free_abroad" }),
          ],
        )).rows[0].note;
        if (saved.purchase_place !== "면세·해외") {
          throw new Error(`the save answered ${JSON.stringify(saved)}`);
        }
        await save(db, OTHER_RECORD, { purchase_place: null });
        // The table itself is not the member's to read.
        await failsWith(
          () => db.query("select * from public.tasting_notes"),
          "permission denied",
        );
      });
      await asUser(db, STRANGER, async () => {
        await failsWith(() => read(db, RECORD), "record_not_found");
        await failsWith(
          () => save(db, RECORD, { serving: ["rocks"] }),
          "record_not_found",
        );
      });
      await db.query("select set_config('request.jwt.claims', '', false)");
      await failsWith(
        () => save(db, RECORD, { serving: ["rocks"] }),
        "authentication_required",
      );
    },
  );

  await t.step(
    "the 취향 tab's records carry the price and the place",
    async () => {
      await asUser(db, OWNER, async () => {
        await save(db, RECORD, { purchase_place: "bar" });
        const { rows } = await db.query<{ history: Record<string, unknown>[] }>(
          "select public.soolgyul_get_my_drink_history(now() - interval '1 day', now() + interval '1 day') as history",
        );
        const byCard = new Map(
          rows[0].history.map((entry) => [entry.card_id, entry]),
        );
        const priced = byCard.get(CARD);
        const plain = byCard.get(OTHER_CARD);
        if (
          priced?.price_won !== 38000 || priced?.purchase_place !== "바" ||
          priced?.memo !== "지울 메모"
        ) {
          throw new Error(`history lost the price: ${JSON.stringify(priced)}`);
        }
        if (plain?.price_won !== null || plain?.purchase_place !== null) {
          throw new Error(`history invented a price: ${JSON.stringify(plain)}`);
        }
      });
    },
  );

  await t.step(
    "anything out of bounds is refused and changes nothing",
    async () => {
      await asUser(db, OWNER, async () => {
        for (
          const bad of [
            { price_won: 0 },
            { price_won: 10000001 },
            { price_won: 1000.5 },
            { price_unit: "bottle" },
            { purchase_place: "가".repeat(101) },
            { purchased_on: 20260905 },
            { appearance: "Ruby Red" },
            { serving: 3 },
            { serving: "neat" },
            { serving: ["Neat"] },
            { serving: [3] },
            { serving: Array.from({ length: 9 }, (_, i) => `way_${i}`) },
            { aroma_memo: "가".repeat(201) },
            { colour: "ruby" },
            [],
          ]
        ) {
          await failsWith(() => save(db, RECORD, bad), "note_invalid");
        }
      });
      const row = await note(db);
      if (row?.purchase_price_won !== 38000 || row?.appearance !== "ruby") {
        throw new Error(
          `a refused note changed the row: ${JSON.stringify(row)}`,
        );
      }
    },
  );

  await t.step(
    "a wine's year is kept, changed and cleared like the other fields",
    async () => {
      await asUser(db, OWNER, async () => {
        const saved = await db.query<{ note: Record<string, unknown> }>(
          "select public.soolgyul_save_my_tasting_note($1, $2::jsonb) as note",
          [OTHER_RECORD, JSON.stringify({ vintage_year: 2018 })],
        );
        expectNote(saved.rows[0].note.vintage_year, 2018, "saved year");
        await save(db, OTHER_RECORD, { vintage_year: 2019, rating: 4 });
        expectNote(
          (await read(db, OTHER_RECORD)).vintage_year,
          2019,
          "changed",
        );
        await save(db, OTHER_RECORD, { vintage_year: null });
        const cleared = await read(db, OTHER_RECORD);
        expectNote(
          [cleared.vintage_year, cleared.rating],
          [null, 4],
          "cleared",
        );
        for (const bad of [999, "2018", 2018.5]) {
          await failsWith(
            () => save(db, OTHER_RECORD, { vintage_year: bad }),
            "note_invalid",
          );
        }
      });
    },
  );

  await t.step(
    "the aromas of the palate and the finish are kept in the order picked, each once, and cleared alone",
    async () => {
      await asUser(db, OWNER, async () => {
        // A record with none reads them as empty lists.
        const blank = await read(db, OTHER_RECORD);
        expectNote(
          [blank.palate_aromas, blank.finish_aromas],
          [[], []],
          "none yet",
        );
        const saved = await db.query<{ note: Record<string, unknown> }>(
          "select public.soolgyul_save_my_tasting_note($1, $2::jsonb) as note",
          [
            OTHER_RECORD,
            JSON.stringify({
              palate_aromas: ["vanilla", "cherry", "vanilla"],
              finish_aromas: ["oak"],
            }),
          ],
        );
        expectNote(
          [saved.rows[0].note.palate_aromas, saved.rows[0].note.finish_aromas],
          [["vanilla", "cherry"], ["oak"]],
          "saved aromas",
        );
        // One stage cleared leaves the other; an empty list clears as null.
        await save(db, OTHER_RECORD, { palate_aromas: [] });
        const one = await read(db, OTHER_RECORD);
        expectNote(
          [one.palate_aromas, one.finish_aromas],
          [[], ["oak"]],
          "palate cleared",
        );
        await save(db, OTHER_RECORD, { finish_aromas: null });
        const none = await read(db, OTHER_RECORD);
        expectNote(
          [none.palate_aromas, none.finish_aromas],
          [[], []],
          "both cleared",
        );
        for (
          const bad of [
            { palate_aromas: "cherry" },
            { palate_aromas: ["Cherry"] },
            { palate_aromas: [3] },
            { palate_aromas: [null] },
            { finish_aromas: ["cherry; drop table"] },
            {
              finish_aromas: Array.from({ length: 41 }, (_, i) => `aroma_${i}`),
            },
          ]
        ) {
          await failsWith(() => save(db, OTHER_RECORD, bad), "note_invalid");
        }
      });
    },
  );

  await t.step(
    "a record kept without its owner keeps the price, not the memo or the rest of the note",
    async () => {
      await db.query(
        "select public.soolgyul_delete_owned_drink_record($1, $2)",
        [CARD, OWNER],
      );
      const { rows } = await db.query<Record<string, unknown>>(
        "select purchase_price_won, purchase_price_unit, record_data from public.retained_drink_records",
      );
      if (
        rows.length !== 1 || rows[0].purchase_price_won !== 38000 ||
        rows[0].purchase_price_unit !== "bottle"
      ) {
        throw new Error(`deleted card lost the price: ${JSON.stringify(rows)}`);
      }
      const kept = JSON.stringify(rows[0]);
      if (kept.includes("지울 메모") || kept.includes("자두")) {
        throw new Error("kept row holds the member's own words");
      }
      expectNote(await note(db), null, "note of a deleted record");
    },
  );
});
