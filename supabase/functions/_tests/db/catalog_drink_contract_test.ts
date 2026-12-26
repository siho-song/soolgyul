import type { PGlite } from "npm:@electric-sql/pglite@0.3.14";
import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asRole, asUser, refusal } from "../helpers/db_session.ts";
import { same } from "../helpers/assert.ts";

// The app receives catalog drinks as the contract's Drink, built on the
// server: the category the record questions use, the photo URL. The search
// answers its own note, whether more pages follow; the 자주 찾는 술 are
// chosen by who asks; the label search answers Drinks.

const WINE = "c0000000-0000-4000-8000-000000000031";
const WHISKY = "c0000000-0000-4000-8000-000000000032";
const RED = "e0000000-0000-4000-8000-000000000031";
const BALVENIE = "e0000000-0000-4000-8000-000000000032";
const MOSCATO = "e0000000-0000-4000-8000-000000000033";
const JOHNNIE = "e0000000-0000-4000-8000-000000000034";
const HIDDEN = "e0000000-0000-4000-8000-000000000035";
const WOMAN = "a0000000-0000-4000-8000-000000000031";
const MAN = "a0000000-0000-4000-8000-000000000032";

type Drink = {
  id: string;
  name: string;
  category: string;
  photo_url: string | null;
  region: string | null;
};
type Answer = {
  drinks: Drink[];
  note: string | null;
  guesses: boolean;
  has_more: boolean;
};

async function setUp(): Promise<PGlite> {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into public.alcohol_categories (id, category_key, name_ko, sort_order) values
      ('${WINE}', 'wine', '와인', 1),
      ('${WHISKY}', 'whisky', '위스키', 2);
    insert into public.alcohol_items (id, name_ko, name_en, alcohol_category_id, publish_status, published_at) values
      ('${RED}', '부르고뉴 루즈', 'Bourgogne Rouge', '${WINE}', 'published', now()),
      ('${BALVENIE}', '발베니 더블우드 12년', 'The Balvenie DoubleWood 12', '${WHISKY}', 'published', now()),
      ('${MOSCATO}', '칸티 모스카토 다스티 DOCG', null, '${WINE}', 'published', now()),
      ('${JOHNNIE}', '조니워커 블랙 라벨', null, '${WHISKY}', 'published', now()),
      ('${HIDDEN}', '글렌피딕 15년', null, '${WHISKY}', 'staging', null);
    insert into public.alcohol_items (name_ko, alcohol_category_id, publish_status, published_at)
      select '세라 ' || n, '${WINE}', 'published', now() from generate_series(1, 25) as n;
    -- the style red_wine and the region tree are seeded by migrations
    update public.alcohol_items
      set style_key = 'red_wine', country_code = 'FR', region_key = 'fr_bourgogne'
      where id = '${RED}';
    insert into public.catalog_media_assets (alcohol_item_id, media_path, publish_status, published_at)
      values ('${RED}', 'wine/${RED}.webp', 'published', now());
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at) values
      ('${WOMAN}', 'woman@example.test', '{"provider":"kakao"}', now()),
      ('${MAN}', 'man@example.test', '{"provider":"kakao"}', now());
    update public.users set gender = 'female', gender_consent_accepted_at = now(), gender_consent_version = 'soolgyul-gender-v1' where id = '${WOMAN}';
    update public.users set gender = 'male', gender_consent_accepted_at = now(), gender_consent_version = 'soolgyul-gender-v1' where id = '${MAN}';
    select public.soolgyul_refresh_label_words();
  `);
  return db;
}

async function search(
  db: PGlite,
  query: string,
  offset = 0,
  kind: string | null = null,
): Promise<Answer> {
  const { rows } = await asRole(
    db,
    "anon",
    null,
    () =>
      db.query<{ answer: Answer }>(
        "select public.soolgyul_search_catalog($1, $2, $3) as answer",
        [query, offset, kind],
      ),
  );
  return rows[0].answer;
}

Deno.test("a drink's category and photo are decided by the server", async () => {
  const db = await setUp();
  try {
    const { rows } = await db.query<{ category: string }>(
      `select public.soolgyul_drink_category(kind, style) as category
       from (values
         ('wine', 'red_wine'), ('wine', 'white_wine'), ('wine', 'sparkling_wine'),
         ('wine', 'rose_wine'), ('wine', null), ('whisky', 'single_malt_whisky'),
         ('sake', null), ('korean_traditional', 'takju'), ('beer', null)
       ) as asked(kind, style)`,
    );
    same(rows.map((row) => row.category), [
      "red_wine",
      "white_wine",
      "sparkling_wine",
      "other",
      "other",
      "whisky",
      "sake",
      "korean_traditional",
      "other",
    ], "categories");

    const red = (await search(db, "부르고뉴 루즈")).drinks[0];
    same(red.id, RED, "the drink found");
    same(red.category, "red_wine", "a red wine");
    same(
      red.photo_url,
      `/storage/v1/object/public/alcohol-product-images/wine/${RED}.webp`,
      "the photo, relative to the server",
    );
    if (!red.region) throw new Error("the region has no name");
  } finally {
    await db.close();
  }
});

Deno.test("the search answers its page, whether more follow and its note", async () => {
  const db = await setUp();
  try {
    const first = await search(db, "세라");
    same(first.drinks.length, 20, "a page of twenty");
    same(first.has_more, true, "more follow a full page");
    same(first.note, null, "nothing to say");
    const second = await search(db, "세라", 20);
    same(second.drinks.length, 5, "the rest");
    same(second.has_more, false, "the last page");
    same(
      new Set([...first.drinks, ...second.drinks].map((d) => d.id)).size,
      25,
      "every drink once",
    );

    await db.exec(`
      update public.alcohol_items set publish_status = 'withdrawn'
      where name_ko in ('세라 21', '세라 22', '세라 23', '세라 24', '세라 25');
    `);
    const fullLastPage = await search(db, "세라", 0, "wine");
    same(fullLastPage.drinks.length, 20, "a full last page");
    same(fullLastPage.has_more, false, "no twenty-first published drink");

    const beer = await search(db, "카스");
    same(
      [beer.drinks, beer.note, beer.has_more],
      [
        [],
        "술결은 와인, 위스키, 사케, 전통주를 다뤄요. 맥주는 다루지 않아요.",
        false,
      ],
      "a kind the catalog does not carry",
    );
    same(
      (await search(db, "이강주")).note,
      "찾으시는 술은 아직 술결에 등록되지 않았어요.",
      "a bottle not listed yet",
    );
    const { rows } = await db.query<{ note: string | null }>(
      `select public.soolgyul_catalog_search_note(kind, guesses) as note
       from (values
         ('mass_market', false), (null, true), (null, false), ('unknown', true)
       ) as asked(kind, guesses)`,
    );
    same(rows.map((row) => row.note), [
      "술결은 와인, 위스키, 사케, 전통주를 다뤄요. 마트에서 흔히 파는 막걸리·청주·매실주는 다루지 않아요.",
      "입력하신 이름과 비슷한 술이에요.",
      null,
      "입력하신 이름과 비슷한 술이에요.",
    ], "notes");

    // The rows the server reads are not the app's.
    for (const role of ["anon", "authenticated"] as const) {
      await asRole(db, role, role === "anon" ? null : MAN, async () => {
        for (
          const sql of [
            "select public.soolgyul_catalog_name_search('세라', 20, 0)",
            "select * from public.soolgyul_search_alcohol_catalog_by_label(array['세라'], 5)",
            "select public.soolgyul_find_label_line_drinks(array['세라'])",
            "select public.soolgyul_find_label_word_drinks(array['세라'], '{}', 5)",
          ]
        ) {
          const refused = await refusal(() => db.query(sql));
          if (!refused?.includes("permission denied")) {
            throw new Error(`${role} ran ${sql}: ${refused}`);
          }
        }
      });
    }
  } finally {
    await db.close();
  }
});

Deno.test("the 자주 찾는 술 follow who asks, and the label search answers Drinks", async () => {
  const db = await setUp();
  try {
    const suggested = async (forEveryone: boolean) => {
      const { rows } = await db.query<{ drinks: Drink[] }>(
        "select public.soolgyul_get_suggested_drinks($1) as drinks",
        [forEveryone],
      );
      return rows[0].drinks.map((drink) => drink.name);
    };
    await db.exec(`
      insert into public.alcohol_items (name_ko, alcohol_category_id, publish_status, published_at) values
        ('발베니 12년 더블우드', '${WHISKY}', 'published', now()),
        ('화요 25', '${WHISKY}', 'published', now());
    `);
    const mens = ["발베니 12년 더블우드", "화요 25"];
    same(
      await asUser(db, WOMAN, () => suggested(false)),
      ["칸티 모스카토 다스티 DOCG", "화요 25", "발베니 12년 더블우드"],
      "a woman's list, a name the catalog lacks left out",
    );
    same(
      await asUser(db, WOMAN, () => suggested(true)),
      mens,
      "the first record's one list",
    );
    same(await asUser(db, MAN, () => suggested(false)), mens, "a man's list");
    same(
      await asRole(db, "anon", null, () => suggested(false)),
      mens,
      "a guest's list",
    );

    // The label-find function asks with the service role.
    const { rows } = await db.query<
      { found: { line: number; drink: Drink }[] }
    >(
      "select public.soolgyul_find_label_line_drinks($1) as found",
      [["zzzz", "부르고뉴 루즈"]],
    );
    const line = rows[0].found.find((row) => row.drink.id === RED);
    same(line?.line, 1, "the drink of the second line");
    same(line?.drink.category, "red_wine", "as a Drink");
  } finally {
    await db.close();
  }
});

Deno.test("a search screen's chip keeps the search and the 자주 찾는 술 to one 주종", async () => {
  const db = await setUp();
  try {
    await db.exec(`
      insert into public.catalog_search_signals (alcohol_item_id, known) values
        ('${RED}', true), ('${BALVENIE}', true), ('${JOHNNIE}', true);
      insert into public.alcohol_items (name_ko, alcohol_category_id, publish_status, published_at)
        select '세라 위스키 ' || n, '${WHISKY}', 'published', now() from generate_series(1, 3) as n;
    `);
    const names = (answer: Answer) => answer.drinks.map((drink) => drink.name);

    const whisky = await search(db, "세라", 0, "whisky");
    same(
      names(whisky),
      ["세라 위스키 1", "세라 위스키 2", "세라 위스키 3"],
      "a name of that 주종 alone",
    );
    same(whisky.has_more, false, "no page past them");
    const wine = await search(db, "세라", 0, "wine");
    same(wine.drinks.length, 20, "a page of the other 주종");
    same(wine.has_more, true, "its next page follows");
    same((await search(db, "세라", 20, "wine")).drinks.length, 5, "the rest");
    same(
      (await search(db, "세라")).drinks.length,
      20,
      "no chip searches every 주종",
    );
    same(
      names(await search(db, "발베니", 0, "wine")),
      [],
      "a bottle of another 주종 is not answered",
    );
    same(
      names(await search(db, "", 0, "whisky")),
      ["발베니 더블우드 12년", "조니워커 블랙 라벨"],
      "nothing typed lists the 주종's known bottles",
    );

    // The chosen bottles: two whiskies out of order, a sake, a whisky of
    // the same name filed as a wine, and one not published.
    await db.exec(`
      insert into public.alcohol_categories (category_key, name_ko, sort_order) values
        ('sake', '사케', 3);
      insert into public.alcohol_items (name_ko, alcohol_category_id, publish_status, published_at) values
        ('로얄살루트 21년', '${WHISKY}', 'published', now()),
        ('발베니 12년 더블우드', '${WHISKY}', 'published', now()),
        ('글렌피딕 15년', '${WINE}', 'published', now()),
        ('히비키 하모니', '${WHISKY}', 'staging', null),
        ('간바레 오또상', (select id from public.alcohol_categories where category_key = 'sake'), 'published', now());
    `);
    const suggested = async (kind: string | null) => {
      const { rows } = await db.query<{ drinks: Drink[] }>(
        "select public.soolgyul_get_suggested_drinks(false, $1) as drinks",
        [kind],
      );
      return rows[0].drinks.map((drink) => drink.name);
    };
    same(
      await asUser(db, WOMAN, () => suggested("whisky")),
      ["발베니 12년 더블우드", "로얄살루트 21년"],
      "the whisky chip's bottles in their order, the same for her",
    );
    same(
      await asUser(db, MAN, () => suggested("whisky")),
      ["발베니 12년 더블우드", "로얄살루트 21년"],
      "and for him: no gender list, no known bottles padding it",
    );
    same(
      await asUser(db, MAN, () => suggested("sake")),
      ["간바레 오또상"],
      "the sake chip's bottles",
    );
    same(
      await asUser(db, MAN, () => suggested("wine")),
      [],
      "a name of another 주종 or none published is left out",
    );
    same(
      await asUser(db, MAN, () => suggested(null)),
      ["발베니 12년 더블우드", "글렌피딕 15년", "간바레 오또상"],
      "no 주종 mixes the 주종s' known bottles, by name alone",
    );
    same(
      await asUser(db, WOMAN, () => suggested(null)),
      [
        "칸티 모스카토 다스티 DOCG",
        "간바레 오또상",
        "발베니 12년 더블우드",
        "글렌피딕 15년",
      ],
      "hers in her own order",
    );
  } finally {
    await db.close();
  }
});
