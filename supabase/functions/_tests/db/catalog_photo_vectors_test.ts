import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asRole, refusal } from "../helpers/db_session.ts";
import { same as assertEquals } from "../helpers/assert.ts";

// The picture search's side of the catalog: the drinks whose catalog photo
// reads nearest a bottle photo's numbers, published ones only, and closed to
// the app.

const WINE = "c0000000-0000-4000-8000-000000000001";
const drinkId = (n: number) =>
  `e0000000-0000-4000-8000-${String(n).padStart(12, "0")}`;

/** A unit vector of 768 numbers that points along [axis], leaning [lean] toward the next axis. */
function vectorAlong(axis: number, lean = 0): string {
  const values = new Array<number>(768).fill(0);
  values[axis] = Math.sqrt(1 - lean * lean);
  values[axis + 1] = lean;
  return `[${values.join(",")}]`;
}

Deno.test("catalog photo vectors", async (t) => {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into public.alcohol_categories (id, category_key, name_ko, sort_order)
      values ('${WINE}', 'wine', '와인', 1);
    insert into public.alcohol_items (id, name_ko, name_en, alcohol_category_id, publish_status, published_at)
      values
      ('${
    drinkId(1)
  }', '포지오 알라 구아르디아', 'Poggio Alla Guardia', '${WINE}', 'published', now()),
      ('${
    drinkId(2)
  }', '구아달마레', 'Guadalmare', '${WINE}', 'published', now()),
      ('${
    drinkId(3)
  }', '사쏘레갈레', 'Sassoregale', '${WINE}', 'published', now()),
      ('${drinkId(4)}', '숨은 와인', 'Hidden Wine', '${WINE}', 'staging', null);
  `);
  const keep = (n: number, vector: string, model = "siglip2-b16-224") =>
    db.query(
      `insert into public.catalog_photo_vectors (alcohol_item_id, media_path, model_key, photo_vector)
       values ($1, $2, $3, $4::extensions.halfvec)`,
      [drinkId(n), `wine/${drinkId(n)}.webp`, model, vector],
    );
  await keep(1, vectorAlong(0));
  await keep(2, vectorAlong(0, 0.6));
  await keep(3, vectorAlong(5));
  await keep(4, vectorAlong(0, 0.1));

  const alike = async (
    photo: string,
    limit: number,
    model = "siglip2-b16-224",
  ) => {
    const { rows } = await db.query<{ drinks: { id: string; name: string }[] }>(
      "select public.soolgyul_find_alike_photo_drinks($1, $2::extensions.halfvec, $3) as drinks",
      [model, photo, limit],
    );
    return rows[0].drinks.map((drink) => drink.name);
  };

  await t.step("nearest first, as the contract's drinks", async () => {
    assertEquals(await alike(vectorAlong(0, 0.2), 4), [
      "포지오 알라 구아르디아",
      "구아달마레",
      "사쏘레갈레",
    ]);
    assertEquals(await alike(vectorAlong(5), 1), ["사쏘레갈레"]);
  });

  await t.step("a drink that is not published is left out", async () => {
    // The hidden wine's photo is the nearest of all: it takes one of the
    // two places asked for and is not answered.
    assertEquals(await alike(vectorAlong(0, 0.1), 2), [
      "포지오 알라 구아르디아",
    ]);
  });

  await t.step(
    "numbers of another picture model are not compared",
    async () => {
      assertEquals(await alike(vectorAlong(0), 3, "another-model"), []);
    },
  );

  await t.step(
    "a drink that leaves the catalog takes its row along",
    async () => {
      await db.query("delete from public.alcohol_items where id = $1", [
        drinkId(3),
      ]);
      assertEquals(await alike(vectorAlong(5), 3), [
        "포지오 알라 구아르디아",
        "구아달마레",
      ]);
    },
  );

  await t.step("closed to the app", async () => {
    for (const role of ["anon", "authenticated"] as const) {
      const table = await refusal(() =>
        asRole(
          db,
          role,
          null,
          () => db.query("select 1 from public.catalog_photo_vectors limit 1"),
        )
      );
      const search = await refusal(() =>
        asRole(db, role, null, () =>
          db.query(
            "select public.soolgyul_find_alike_photo_drinks('m', $1::extensions.halfvec, 1)",
            [vectorAlong(0)],
          ))
      );
      assertEquals([
        /permission denied/.test(table ?? ""),
        /permission denied/.test(search ?? ""),
      ], [true, true]);
    }
  });
});
