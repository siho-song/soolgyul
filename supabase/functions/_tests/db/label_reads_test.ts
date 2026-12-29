import { PGlite } from "npm:@electric-sql/pglite@0.3.14";
import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { same } from "../helpers/assert.ts";

// A bottle the label search did not find, as the model read it: a temporary
// drink published from the reading, the same drink answered again rather than
// made twice, a reading that names nothing kept for research, and photos due
// to go once settled or old.

const WINE = "c0000000-0000-4000-8000-000000000001";
const HELD = "b0000000-0000-4000-8000-000000000001";
const MAKER = "a0000000-0000-4000-8000-000000000001";
const PHOTO = "label-reads/00000000-0000-4000-8000-000000000001.jpg";

async function setUp() {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into public.alcohol_categories (id, category_key, name_ko, sort_order)
      values ('${WINE}', 'wine', '와인', 1);
    insert into public.producers (id, producer_key, name_en, name_ko)
      values ('${MAKER}', 'can_descregut', 'Can Descregut', '칸 데스크레굿');
    insert into public.alcohol_items (id, name_ko, name_en, alcohol_category_id, publish_status,
        published_at, producer_id, region_key, country_code)
      values ('${HELD}', '데스크레굿 브뤼 나뛰레', 'Descregut Brut Nature', '${WINE}', 'published',
        now(), '${MAKER}', 'es_penedes', 'ES');
  `);
  return db;
}

type Drink = {
  id: string;
  name: string;
  category_key: string;
  style_key: string | null;
  region: string | null;
};

const keep = (
  db: PGlite,
  drink: Record<string, unknown> | null,
  photo: string | null = PHOTO,
) =>
  db.query<{ value: Drink | null }>(
    "select public.soolgyul_keep_label_read($1, $2, $3, $4) as value",
    [
      ["CAN DESCREGUT", "CORPINNAT"],
      { style: "sparkling_wine", settled: drink !== null },
      photo,
      drink,
    ],
  ).then((result) => result.rows[0].value);

const reads = (db: PGlite) =>
  db.query<
    { state: string; alcohol_item_id: string | null; photo_path: string | null }
  >(
    "select state, alcohol_item_id, photo_path from public.label_reads order by created_at, state",
  ).then((result) => result.rows);

const corpinnat = {
  category_key: "wine",
  style_key: "sparkling_wine",
  name: "Can Descregut Corpinnat",
  maker: "Can Descregut",
  abv: 12,
  vintage: 2019,
  age: 0,
  country_code: "ES",
  region_key: null,
  grape_variety_keys: ["xarel_lo"],
  ingredient_keys: ["grape", "no_such_ingredient"],
  production_process_keys: ["bottle_secondary_fermentation"],
};

Deno.test("a sure reading links the maker without inferring the bottle's place", async () => {
  const db = await setUp();
  const drink = await keep(db, corpinnat);
  if (drink === null) throw new Error("no drink");
  same(drink.name, "Can Descregut Corpinnat");
  same(drink.style_key, "sparkling_wine");
  const { rows: [item] } = await db.query<Record<string, unknown>>(
    `select publish_status, producer_id, region_key, vintage_year, abv_percent::float as abv,
       ingredient_keys, production_process_keys, grape_variety_keys
     from public.alcohol_items where id = $1`,
    [drink.id],
  );
  same(item, {
    publish_status: "published",
    producer_id: MAKER,
    region_key: null,
    // A wine's vintage is a row under it, not the wine's own.
    vintage_year: null,
    abv: 12,
    ingredient_keys: ["grape"],
    production_process_keys: ["bottle_secondary_fermentation"],
    grape_variety_keys: ["xarel_lo"],
  });
  // The same label again is the same temporary drink.
  const again = await keep(db, {
    ...corpinnat,
    name: "CAN DESCREGUT  corpinnat",
  });
  same(again?.id, drink.id);
  same((await reads(db)).map((r) => [r.state, r.alcohol_item_id]), [
    ["temporary", drink.id],
    ["temporary", drink.id],
  ]);
  await db.close();
});

Deno.test("labels preserve explicit compatible facts and skip guesses and conflicting keys", async () => {
  const db = await setUp();
  try {
    for (
      const [name, region, expected] of [
        ["explicit", "es_penedes", "es_penedes"],
        ["wrong country", "fr_bourgogne", null],
        ["wrong category", "gb_islay", null],
      ]
    ) {
      const drink = await keep(db, {
        ...corpinnat,
        name,
        region_key: region,
        age: 12.5,
        abv: 13.235,
        ingredient_keys: ["grape", "rice_omachi"],
        production_process_keys: [
          "bottle_secondary_fermentation",
          "kimoto_starter",
        ],
      });
      if (!drink) throw new Error("valid label lost");
      const { rows } = await db.query(
        "select region_key, age_statement_years, abv_percent, ingredient_keys, production_process_keys from public.alcohol_items where id=$1",
        [drink.id],
      );
      same(rows, [{
        region_key: expected,
        age_statement_years: null,
        abv_percent: null,
        ingredient_keys: ["grape"],
        production_process_keys: ["bottle_secondary_fermentation"],
      }]);
    }
  } finally {
    await db.close();
  }
});

Deno.test("a drink the catalog holds by that name is answered, not made again", async () => {
  const db = await setUp();
  const drink = await keep(db, { ...corpinnat, name: "Descregut Brut Nature" });
  same(drink?.id, HELD);
  same((await reads(db)).map((r) => r.state), ["matched"]);
  await db.close();
});

Deno.test("a reading that names no drink waits with its photo; settled or old photos are due", async () => {
  const db = await setUp();
  same(await keep(db, null), null);
  await keep(db, null, null);
  same((await reads(db)).map((r) => [r.state, r.photo_path ?? ""]).sort(), [
    ["preparing", ""],
    ["preparing", PHOTO],
  ]);
  const due = () =>
    db.query<{ photo_path: string }>(
      "select photo_path from public.soolgyul_due_label_read_photos()",
    )
      .then((result) => result.rows.map((row) => row.photo_path));
  same(await due(), []);
  await db.exec(
    "update public.label_reads set created_at = now() - interval '91 days'",
  );
  same(await due(), [PHOTO]);
  const { rows: [read] } = await db.query<{ id: string }>(
    "select id from public.label_reads where photo_path is not null",
  );
  await db.query("select public.soolgyul_forget_label_read_photo($1)", [
    read.id,
  ]);
  same(await due(), []);
  await db.close();
});

Deno.test("only the service role keeps readings", async () => {
  const db = await setUp();
  const { rows } = await db.query<{ member: boolean; service: boolean }>(`
    select has_function_privilege('authenticated', 'public.soolgyul_keep_label_read(text[], jsonb, text, jsonb)', 'execute') as member,
           has_function_privilege('service_role', 'public.soolgyul_keep_label_read(text[], jsonb, text, jsonb)', 'execute') as service
  `);
  same(rows[0], { member: false, service: true });
  await db.close();
});
