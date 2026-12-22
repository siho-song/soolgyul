import { PGlite } from "npm:@electric-sql/pglite@0.3.14";
import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asRole, asUser, refusal, sortedJson } from "../helpers/db_session.ts";
import { same } from "../helpers/assert.ts";

// 최근 판정한 술: each camera or album judgment keeps the drinks it found, in
// the order found, under the id the app made for it; more found later joins
// the same judgment. The label-find, photo-drinks and fit-list functions add
// to it for the member with the service role, after judging which to keep,
// and note when they left drinks out. The list reads newest first, one
// source or all, each drink as the contract's Drink; the member takes one
// out or all. The last fifty stay. Nobody else reads them, and no client
// touches the table itself.

const OWNER = "a0000000-0000-4000-8000-000000000091";
const STRANGER = "a0000000-0000-4000-8000-000000000092";
const UNFINISHED = "a0000000-0000-4000-8000-000000000093";
const WINE = "c0000000-0000-4000-8000-000000000041";
const SHOWN = "b0000000-0000-4000-8000-000000000041";
const SECOND = "b0000000-0000-4000-8000-000000000042";
const DRAFT = "b0000000-0000-4000-8000-000000000043";

async function setUp(): Promise<PGlite> {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at) values
      ('${OWNER}', 'owner@example.test', '{"provider":"kakao"}', now()),
      ('${STRANGER}', 'stranger@example.test', '{"provider":"kakao"}', now()),
      ('${UNFINISHED}', 'unfinished@example.test', '{"provider":"kakao"}', now());
    insert into public.alcohol_categories (id, category_key, name_ko, sort_order, interest_key) values
      ('${WINE}', 'wine', '와인', 1, 'wine');
    insert into public.alcohol_items
      (id, name_ko, name_en, alcohol_category_id, abv_percent, country_code, publish_status, published_at)
    values
      ('${SHOWN}', '샤토 테스트', 'Chateau Test', '${WINE}', 13.5, 'FR', 'published', now()),
      ('${SECOND}', '두 번째 병', null, '${WINE}', null, null, 'published', now()),
      ('${DRAFT}', '아직 안 나온 병', null, '${WINE}', null, null, 'staging', null);
    insert into public.catalog_media_assets (alcohol_item_id, media_path, publish_status, published_at) values
      ('${SHOWN}', 'wine/${SHOWN}.webp', 'published', now());
  `);
  for (const [user, name] of [[OWNER, "주인장"], [STRANGER, "손님"]]) {
    await asUser(db, user, () =>
      db.query(
        `select public.soolgyul_complete_my_profile(
           gen_random_uuid(), $1, date '1990-03-21', true, 'soolgyul-terms-v1',
           'soolgyul-privacy-v1', 'soolgyul-marketing-v1', true, true, false)`,
        [name],
      ));
  }
  return db;
}

type Judgment = {
  id: string;
  source: string;
  judged_at: string;
  drinks: ({ id: string } & Record<string, unknown>)[];
};
type Page = { total: number; judgments: Judgment[] };

type Held = {
  judgment_id: string;
  revision: number;
  left_out: boolean;
  drinks: { id: string }[];
};

/** Adds to [user]'s judgment as the functions do; a new one when none is given. */
async function add(
  db: PGlite,
  user: string,
  source: string,
  drinks: string[],
  judgment: string = crypto.randomUUID(),
  leftOut = false,
): Promise<Held> {
  const { rows } = await db.query<{ held: Held }>(
    "select public.soolgyul_add_to_fit_list_for($1, $2, $3, $4::uuid[], $5) as held",
    [user, judgment, source, drinks, leftOut],
  );
  return rows[0].held;
}

/** Keeps a judgment for [user]; its id, `null` when nothing was kept. */
async function keep(
  db: PGlite,
  user: string,
  source: string,
  drinks: string[],
  judgment?: string,
): Promise<string | null> {
  const held = await add(db, user, source, drinks, judgment);
  return held.revision === 0 ? null : held.judgment_id;
}

async function held(db: PGlite, user: string, judgment: string): Promise<Held> {
  const { rows } = await db.query<{ held: Held }>(
    "select public.soolgyul_get_fit_list_for($1, $2) as held",
    [user, judgment],
  );
  return rows[0].held;
}

async function list(
  db: PGlite,
  source: string | null = null,
  offset = 0,
  limit = 20,
): Promise<Page> {
  const { rows } = await db.query<{ page: Page }>(
    "select public.soolgyul_get_my_fit_judgments($1, $2, $3) as page",
    [source, offset, limit],
  );
  return rows[0].page;
}
const remove = (db: PGlite, ...judgments: string[]) =>
  db.query("select public.soolgyul_delete_my_fit_judgments($1::uuid[])", [
    judgments,
  ]);
const clear = (db: PGlite) =>
  db.query("select public.soolgyul_clear_my_fit_judgments()");
const judgedAt = (db: PGlite, judgment: string, at: string) =>
  db.exec(
    `update public.user_fit_judgments set judged_at = '${at}' where id = '${judgment}'`,
  );

Deno.test("a judgment keeps its drinks in order, grows, and reads as Drinks", async () => {
  const db = await setUp();
  try {
    // An unpublished or doubled drink is not kept.
    const menu =
      (await keep(db, OWNER, "menu", [SECOND, DRAFT, SHOWN, SECOND]))!;
    // More photos read: the same judgment, only new drinks joining at the end.
    const grown = await add(db, OWNER, "menu", [SHOWN, SECOND], menu);
    same(grown.judgment_id, menu, "same judgment");
    same(grown.drinks.map((d) => d.id), [SECOND, SHOWN], "nothing twice");
    same([grown.revision, grown.left_out], [2, false], "counted");
    // Drinks found that the list does not show are only noted.
    const noted = await add(db, OWNER, "menu", [], menu, true);
    same([noted.revision, noted.left_out], [3, true], "left out noted");
    same(await held(db, OWNER, menu), noted, "read back");
    const album = await keep(db, OWNER, "album", [SHOWN]);
    await judgedAt(db, menu, "2026-11-01T00:00:00Z");
    await judgedAt(db, album!, "2026-11-02T00:00:00Z");

    await asUser(db, OWNER, async () => {
      const page = await list(db);
      same(page.total, 2, "total");
      same(page.judgments.map((j) => j.id), [album, menu], "newest first");
      same(page.judgments[1].source, "menu", "source");
      same(
        page.judgments[1].drinks.map((drink) => drink.id),
        [SECOND, SHOWN],
        "drinks in the order found",
      );
      same(
        sortedJson(page.judgments[0].drinks[0]),
        sortedJson({
          id: SHOWN,
          name: "샤토 테스트",
          name_en: "Chateau Test",
          category: "other",
          category_key: "wine",
          style_key: null,
          style_label: "와인",
          abv: 13.5,
          country_code: "FR",
          region: null,
          photo_url:
            `/storage/v1/object/public/alcohol-product-images/wine/${SHOWN}.webp`,
        }),
        "a Drink",
      );
      same(
        (await list(db, "menu")).judgments.map((j) => j.id),
        [menu],
        "one source",
      );
      same(
        (await list(db, null, 1, 1)).judgments.map((j) => j.id),
        [menu],
        "second page",
      );
    });
    // Nothing published found: nothing kept.
    same(await keep(db, OWNER, "bottle", [DRAFT]), null, "nothing kept");
    // Only drinks it does not show: a judgment with none, off the list.
    const unshown = await add(db, OWNER, "bottle", [], undefined, true);
    same([unshown.revision, unshown.left_out], [1, true], "kept as left out");
    await asUser(db, OWNER, async () => {
      same((await list(db)).total, 2, "still two");
    });

    // A drink taken off the shelf leaves its lists; a list left empty goes.
    await db.exec(
      `update public.alcohol_items set publish_status = 'withdrawn' where id = '${SHOWN}'`,
    );
    await asUser(db, OWNER, async () => {
      const page = await list(db);
      same(page.judgments.map((j) => j.id), [menu], "the empty one is skipped");
      same(page.judgments[0].drinks.map((d) => d.id), [SECOND], "left drinks");
    });
    await db.exec(
      `update public.alcohol_items set publish_status = 'published' where id = '${SHOWN}'`,
    );

    await asUser(db, OWNER, async () => {
      await remove(db, menu);
      await remove(db, menu);
      same((await list(db)).judgments.map((j) => j.id), [album], "taken out");
    });
    // Several picked go together.
    const third = (await keep(db, OWNER, "bottle", [SECOND]))!;
    await asUser(db, OWNER, async () => {
      await remove(db, album!, third);
      same((await list(db)).total, 0, "picked ones taken out");
    });
    await keep(db, OWNER, "menu", [SHOWN]);
    await asUser(db, OWNER, async () => {
      await clear(db);
      same((await list(db)).total, 0, "cleared");
    });
  } finally {
    await db.close();
  }
});

Deno.test("only the last fifty judgments stay", async () => {
  const db = await setUp();
  try {
    const ids: string[] = [];
    for (let i = 0; i < 51; i++) {
      const id = (await keep(db, OWNER, "bottle", [SHOWN]))!;
      await judgedAt(db, id, `2026-11-01T00:${String(i).padStart(2, "0")}:00Z`);
      ids.push(id);
    }
    // The fifty-first pushes out the oldest, which was set before it came.
    const kept = await db.query<{ id: string }>(
      "select id::text from public.user_fit_judgments order by judged_at",
    );
    same(kept.rows.length, 50, "fifty kept");
    same(kept.rows.map((row) => row.id).includes(ids[0]), false, "oldest gone");
  } finally {
    await db.close();
  }
});

Deno.test("judgments are the owner's alone, and only a finished sign-up keeps one", async () => {
  const db = await setUp();
  try {
    const mine = (await keep(db, OWNER, "menu", [SHOWN]))!;

    await asUser(db, STRANGER, async () => {
      same((await list(db)).total, 0, "a stranger's list is empty");
      // Taking out or clearing touches nobody else's.
      await remove(db, mine);
      await clear(db);
    });
    for (
      const call of [
        () => keep(db, STRANGER, "menu", [SECOND], mine),
        () => held(db, STRANGER, mine),
      ]
    ) {
      const taken = await refusal(call);
      if (!taken?.includes("judgment_not_found")) {
        throw new Error(`a stranger reached a judgment: ${taken}`);
      }
    }
    const still = await db.query("select 1 from public.user_fit_judgments");
    same(still.rows.length, 1, "the owner's judgment is still there");

    for (
      const [call, message] of [
        [() => keep(db, OWNER, "shelf", [SHOWN]), "judgment_source_invalid"],
        // The same judgment under another source is not it.
        [() => keep(db, OWNER, "album", [SHOWN], mine), "judgment_not_found"],
        [
          () => keep(db, UNFINISHED, "menu", [SHOWN]),
          "active_account_required",
        ],
      ] as [() => Promise<unknown>, string][]
    ) {
      const refused = await refusal(call);
      if (!refused?.includes(message)) {
        throw new Error(`expected ${message}, got ${refused}`);
      }
    }

    await asUser(db, OWNER, async () => {
      for (
        const [call, message] of [
          // Only the functions keep and read a judgment.
          [() => keep(db, OWNER, "menu", [SHOWN]), "permission denied"],
          [() => held(db, OWNER, mine), "permission denied"],
          [
            () => db.query("select * from public.user_fit_judgments"),
            "permission denied",
          ],
          [
            () =>
              db.query(
                `insert into public.user_fit_judgments (user_id, source, drink_ids)
                 values ('${OWNER}', 'menu', array['${SECOND}']::uuid[])`,
              ),
            "permission denied",
          ],
          [
            () => db.query("delete from public.user_fit_judgments"),
            "permission denied",
          ],
        ] as [() => Promise<unknown>, string][]
      ) {
        const refused = await refusal(call);
        if (!refused?.includes(message)) {
          throw new Error(`expected ${message}, got ${refused}`);
        }
      }
    });

    await asRole(db, "anon", null, async () => {
      for (
        const call of [
          () => keep(db, OWNER, "menu", [SHOWN]),
          () => remove(db, mine),
          () => clear(db),
          () => list(db),
          () => db.query("select * from public.user_fit_judgments"),
        ]
      ) {
        const refused = await refusal(call);
        if (!refused?.includes("permission denied")) {
          throw new Error(`a visitor reached the judgments: ${refused}`);
        }
      }
    });

    // The camera's finds and misses are counted for the member by the
    // server; a client cannot count for someone else.
    await db.query(
      "select public.soolgyul_record_discovery_event_for($1, 'label_match', 'taste_fit', $2, 'chateau')",
      [OWNER, SHOWN],
    );
    const counted = await db.query<{ user_id: string; kind: string }>(
      "select user_id::text, kind from public.drink_discovery_events",
    );
    same(counted.rows, [{ user_id: OWNER, kind: "label_match" }], "counted");
    await asUser(db, STRANGER, async () => {
      const refused = await refusal(() =>
        db.query(
          "select public.soolgyul_record_discovery_event_for($1, 'label_match', 'taste_fit', null, null)",
          [OWNER],
        )
      );
      if (!refused?.includes("permission denied")) {
        throw new Error(`a member counted for another: ${refused}`);
      }
      // Their own count still goes through the app's call.
      await db.query(
        "select public.soolgyul_record_discovery_event('fit_view', 'taste_fit', null, null)",
      );
    });
    same(
      (await db.query("select 1 from public.drink_discovery_events")).rows
        .length,
      2,
      "the member's own count",
    );

    // The judgments go with the account.
    await db.exec(`delete from auth.users where id = '${OWNER}'`);
    const left = await db.query("select 1 from public.user_fit_judgments");
    same(left.rows.length, 0, "the account's judgments go with it");
  } finally {
    await db.close();
  }
});

Deno.test("full scans are private, member-only, opt-in and expire with retryable storage cleanup", async () => {
  const db = await setUp();
  const id = crypto.randomUUID();
  const fresh = crypto.randomUUID();
  const missing = crypto.randomUUID();
  const reserve = async (user: string, shot: string, consent = "scan-v1") =>
    (await db.query<{ path: string | null }>(
      `select public.soolgyul_reserve_scan_photo($1, $2, 'menu', $3, null,
        array['테스트'], false, 'sure', array['${SHOWN}']::uuid[], 'model') as path`,
      [user, shot, consent],
    )).rows[0].path;
  const expire = async () =>
    (await db.query<{ path: string }>(
      "select public.soolgyul_expire_scan_photos() as path",
    )).rows.map((r) => r.path);
  try {
    for (const role of ["anon", "authenticated"] as const) {
      const caller = role === "anon" ? null : OWNER;
      for (
        const action of [
          () => reserve(OWNER, id),
          expire,
          () => db.query("select * from public.scan_photos"),
        ]
      ) {
        const message = await refusal(() =>
          asRole(db, role, caller, async () => {
            await action();
          })
        );
        same(message?.includes("permission denied"), true);
      }
    }
    same(await reserve(UNFINISHED, id), null);
    same(await reserve(OWNER, id, "missing"), null);
    const path = await reserve(OWNER, id);
    same(path, `scan-photos/menu/${id}.jpg`);
    same(await reserve(OWNER, id), null);
    const other = await reserve(OWNER, fresh);
    await reserve(OWNER, missing);
    await db.query(
      `insert into storage.objects(bucket_id,name)
      values ('soolgyul-private', $1), ('soolgyul-private', $2),
      ('soolgyul-private','label-reads/${id}.jpg')`,
      [path, other],
    );
    const visible = await asUser(
      db,
      OWNER,
      () =>
        db.query("select name from storage.objects where name = $1", [path]),
    );
    same(visible.rows, []);
    same(await expire(), []);
    await db.query(
      "update public.scan_photos set created_at=now()-interval '90 days' where id=$1",
      [id],
    );
    await db.query(
      "update public.scan_photos set created_at=now()-interval '2 hours' where id=$1",
      [missing],
    );
    same(await expire(), [path]);
    same((await db.query("select id from public.scan_photos")).rows, [{
      id: fresh,
    }]);
    // A failed Storage call still leaves the path for the next run.
    same(await reserve(OWNER, id), null);
    same(await expire(), [path]);
    await db.query("delete from storage.objects where name=$1", [path]);
    same(await expire(), []);
  } finally {
    await db.close();
  }
});
