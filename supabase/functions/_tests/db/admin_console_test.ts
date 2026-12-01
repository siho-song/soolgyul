import { PGlite } from "npm:@electric-sql/pglite@0.3.14";
import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asUser, refusal } from "../helpers/db_session.ts";
import { same } from "../helpers/assert.ts";

// The administrator web's functions: the caller's role, every post with its
// photos' URLs, and the photo work the server checks (a key handed out for
// the post, the uploaded file present, the post editable by the caller).

const MEMBER = "a0000000-0000-4000-8000-000000000081";
const EDITOR = "a0000000-0000-4000-8000-000000000082";
const ADMIN = "a0000000-0000-4000-8000-000000000083";
const DRAFT = "d0000000-0000-4000-8000-000000000081";
const PUBLISHED = "d0000000-0000-4000-8000-000000000082";

async function setUp() {
  const db = await createSupabaseLikeDatabase();
  await db.exec(`
    insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at) values
      ('${MEMBER}', 'member@example.test', '{"provider":"google"}', now()),
      ('${EDITOR}', 'editor@admin.soolgyul.com', '{"provider":"email","soolgyul_staff":"true"}', now()),
      ('${ADMIN}', 'admin@admin.soolgyul.com', '{"provider":"email","soolgyul_staff":"true"}', now());
    insert into public.admin_user_roles (user_id, role) values
      ('${EDITOR}', 'editor'), ('${ADMIN}', 'admin');
    insert into public.editorial_articles (id, body, status, updated_at) values
      ('${DRAFT}', '초안', 'draft', now()),
      ('${PUBLISHED}', '발행 글', 'published', now() - interval '1 day');
    insert into public.editorial_article_media_assets
      (id, article_id, storage_bucket, storage_object_path, sort_order) values
      ('e0000000-0000-4000-8000-000000000081', '${PUBLISHED}', 'soolgyul-editorial', '${PUBLISHED}/b.jpg', 1),
      ('e0000000-0000-4000-8000-000000000082', '${PUBLISHED}', 'flutter-assets', 'assets/editorial/a.jpg', 0);
  `);
  return db;
}

const call = <T>(db: PGlite, sql: string, params: unknown[] = []) =>
  db.query<{ value: T }>(`select ${sql} as value`, params).then((result) =>
    result.rows[0].value
  );

/** Hands out a key for [article] and puts a file there, as the upload does. */
async function uploaded(db: PGlite, user: string, article: string) {
  const key = await asUser(
    db,
    user,
    () =>
      call<string>(
        db,
        "public.soolgyul_admin_new_editorial_photo_key($1, 'jpeg')",
        [article],
      ),
  );
  await db.query(
    "insert into storage.objects (bucket_id, name) values ('soolgyul-editorial', $1)",
    [key],
  );
  return key;
}

Deno.test("the role is the caller's own, and only staff list the posts", async () => {
  const db = await setUp();
  try {
    const role = (user: string) =>
      asUser(
        db,
        user,
        () => call<string | null>(db, "public.soolgyul_admin_get_my_role()"),
      );
    same(await role(ADMIN), "admin");
    same(await role(EDITOR), "editor");
    same(await role(MEMBER), null);

    const posts = await asUser(
      db,
      EDITOR,
      () =>
        call<Array<{ id: string; photos: unknown[] }>>(
          db,
          "public.soolgyul_admin_list_editorial_articles()",
        ),
    );
    same(
      posts.map((post) => post.id),
      [DRAFT, PUBLISHED],
      "last changed first",
    );
    same(posts[1].photos, [
      {
        id: "e0000000-0000-4000-8000-000000000082",
        url: null,
        alt_text: null,
        app_asset: "assets/editorial/a.jpg",
      },
      {
        id: "e0000000-0000-4000-8000-000000000081",
        url: `/storage/v1/object/public/soolgyul-editorial/${PUBLISHED}/b.jpg`,
        alt_text: null,
        app_asset: null,
      },
    ], "photos in gallery order, URLs made here");

    const member = await asUser(
      db,
      MEMBER,
      () =>
        refusal(() =>
          call(db, "public.soolgyul_admin_list_editorial_articles()")
        ),
    );
    same(member?.includes("admin_role_required"), true, member ?? "");
  } finally {
    await db.close();
  }
});

Deno.test("an uploaded photo is added once, at the end, by the key handed out", async () => {
  const db = await setUp();
  try {
    const key = await uploaded(db, EDITOR, DRAFT);
    same(
      new RegExp(`^${DRAFT}/[0-9a-f-]{36}\\.jpg$`).test(key),
      true,
      key,
    );
    const add = (user: string, article: string, upload: string) =>
      asUser(db, user, () =>
        call<{ id: string; url: string }>(
          db,
          "public.soolgyul_admin_add_editorial_photo($1, $2)",
          [article, upload],
        ));
    const first = await add(EDITOR, DRAFT, key);
    same(first.url, `/storage/v1/object/public/soolgyul-editorial/${key}`);
    same((await add(EDITOR, DRAFT, key)).id, first.id, "added again, the same");
    const second = await add(EDITOR, DRAFT, await uploaded(db, EDITOR, DRAFT));
    const { rows } = await db.query<{ id: string; sort_order: number }>(
      "select id, sort_order from public.editorial_article_media_assets where article_id = $1 order by sort_order",
      [DRAFT],
    );
    same(rows, [{ id: first.id, sort_order: 0 }, {
      id: second.id,
      sort_order: 1,
    }]);

    // A key never uploaded, or handed out for another post, adds nothing.
    const notThere = `${DRAFT}/f0000000-0000-4000-8000-000000000001.jpg`;
    for (const [article, upload] of [[DRAFT, notThere], [PUBLISHED, key]]) {
      const message = await refusal(() => add(ADMIN, article, upload));
      same(message?.includes("photo_upload_not_found"), true, message ?? "");
    }
  } finally {
    await db.close();
  }
});

Deno.test("an editor changes only drafts' photos; a member none", async () => {
  const db = await setUp();
  try {
    const published = "e0000000-0000-4000-8000-000000000081";
    for (
      const [user, sql, params, code] of [
        [EDITOR, "public.soolgyul_admin_new_editorial_photo_key($1, 'png')", [
          PUBLISHED,
        ], "article_not_editable"],
        [EDITOR, "public.soolgyul_admin_delete_editorial_photo($1)", [
          published,
        ], "article_not_editable"],
        [EDITOR, "public.soolgyul_admin_reorder_editorial_photos($1, '{}')", [
          PUBLISHED,
        ], "article_not_editable"],
        [MEMBER, "public.soolgyul_admin_new_editorial_photo_key($1, 'png')", [
          DRAFT,
        ], "admin_role_required"],
        [MEMBER, "public.soolgyul_admin_delete_editorial_photo($1)", [
          published,
        ], "admin_role_required"],
        [ADMIN, "public.soolgyul_admin_new_editorial_photo_key($1, 'gif')", [
          DRAFT,
        ], "photo_format_invalid"],
        [ADMIN, "public.soolgyul_admin_new_editorial_photo_key($1, 'png')", [
          "d0000000-0000-4000-8000-000000000099",
        ], "article_not_found"],
        [ADMIN, "public.soolgyul_admin_delete_editorial_photo($1)", [
          "e0000000-0000-4000-8000-000000000099",
        ], "photo_not_found"],
      ] as const
    ) {
      const message = await asUser(
        db,
        user,
        () => refusal(() => call(db, sql, [...params])),
      );
      same(message?.includes(code), true, `${sql}: ${message}`);
    }
  } finally {
    await db.close();
  }
});

Deno.test("an admin reorders and deletes; a stored file's key comes back", async () => {
  const db = await setUp();
  try {
    const stored = "e0000000-0000-4000-8000-000000000081";
    const shipped = "e0000000-0000-4000-8000-000000000082";
    await asUser(
      db,
      ADMIN,
      () =>
        call(db, "public.soolgyul_admin_reorder_editorial_photos($1, $2)", [
          PUBLISHED,
          [stored, shipped],
        ]),
    );
    const { rows } = await db.query<{ id: string }>(
      "select id from public.editorial_article_media_assets order by sort_order",
    );
    same(
      rows.map((row) => row.id),
      [stored, shipped],
      "the first is the cover",
    );

    const removed = (photo: string) =>
      asUser(
        db,
        ADMIN,
        () =>
          call<string | null>(
            db,
            "public.soolgyul_admin_delete_editorial_photo($1)",
            [photo],
          ),
      );
    same(await removed(stored), `${PUBLISHED}/b.jpg`);
    same(await removed(shipped), null, "a shipped photo has no file");
    same(
      (await db.query("select 1 from public.editorial_article_media_assets"))
        .rows.length,
      0,
    );
  } finally {
    await db.close();
  }
});

Deno.test("an upload never added is freed for removal; one in use or out of reach is not", async () => {
  const db = await setUp();
  try {
    const discard = (user: string, key: string) =>
      asUser(db, user, () =>
        call<string | null>(
          db,
          "public.soolgyul_admin_discard_editorial_photo_upload($1)",
          [key],
        ));
    const unused = await uploaded(db, EDITOR, DRAFT);
    same(await discard(EDITOR, unused), unused, "an unused upload");

    const used = await uploaded(db, EDITOR, DRAFT);
    await asUser(
      db,
      EDITOR,
      () =>
        call(db, "public.soolgyul_admin_add_editorial_photo($1, $2)", [
          DRAFT,
          used,
        ]),
    );
    same(await discard(EDITOR, used), null, "a photo's file stays");

    const published = await uploaded(db, ADMIN, PUBLISHED);
    for (
      const [user, key, code] of [
        [EDITOR, published, "article_not_editable"],
        [MEMBER, unused, "admin_role_required"],
        [ADMIN, "../other.jpg", "photo_upload_not_found"],
        [
          ADMIN,
          "d0000000-0000-4000-8000-0000000000ff/f0000000-0000-4000-8000-000000000001.jpg",
          "article_not_found",
        ],
      ]
    ) {
      const message = await refusal(() => discard(user, key));
      same(message?.includes(code), true, message ?? "");
    }
  } finally {
    await db.close();
  }
});
