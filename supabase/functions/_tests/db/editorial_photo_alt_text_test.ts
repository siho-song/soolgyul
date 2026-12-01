import { PGlite } from "npm:@electric-sql/pglite@0.3.14";
import { createSupabaseLikeDatabase } from "../helpers/pglite_supabase.ts";
import { asRole, asUser, failsWith } from "../helpers/db_session.ts";
import { same } from "../helpers/assert.ts";

// A post photo may keep what a screen reader says for it. An editor writes
// it on a draft's photo through describeAdminArticlePhotos, a blank one is
// refused, the console lists it with the photo, and readers get it with the
// photo once the post is published.

const EDITOR = "a0000000-0000-4000-8000-000000000081";
const ARTICLE = "d0000000-0000-4000-8000-000000000081";
const OTHER = "d0000000-0000-4000-8000-000000000082";
const MEDIA = "e0000000-0000-4000-8000-000000000081";
const OTHER_MEDIA = "e0000000-0000-4000-8000-000000000082";

const call = <T>(db: PGlite, sql: string, params: unknown[] = []) =>
  db.query<{ value: T }>(`select ${sql} as value`, params).then((result) =>
    result.rows[0].value
  );

type Photo = { id: string; alt_text: string | null };

Deno.test("a post photo keeps its screen-reader description", async () => {
  const db = await createSupabaseLikeDatabase();
  try {
    await db.exec(`
      insert into auth.users (id, email, raw_app_meta_data, last_sign_in_at)
        values ('${EDITOR}', 'editor@admin.soolgyul.com', '{"provider":"email","soolgyul_staff":"true"}', now());
      insert into public.admin_user_roles (user_id, role) values ('${EDITOR}', 'editor');
      insert into public.editorial_articles (id, body, status) values
        ('${ARTICLE}', '', 'draft'), ('${OTHER}', '', 'draft');
      insert into public.editorial_article_media_assets
        (id, article_id, storage_bucket, storage_object_path)
      values
        ('${MEDIA}', '${ARTICLE}', 'soolgyul-editorial', 'articles/a/cover.webp'),
        ('${OTHER_MEDIA}', '${OTHER}', 'soolgyul-editorial', 'articles/b/cover.webp');
    `);
    const describe = (altTexts: Record<string, string | null>) =>
      call(
        db,
        "public.soolgyul_admin_describe_editorial_photos($1, $2::jsonb)",
        [ARTICLE, JSON.stringify(altTexts)],
      );
    const listed = async () => {
      const articles = await call<
        { id: string; photos: Photo[] }[]
      >(db, "public.soolgyul_admin_list_editorial_articles()");
      return articles.flatMap((article) => article.photos);
    };

    await asUser(db, EDITOR, async () => {
      await describe({ [MEDIA]: "  잔 모양 세 가지 " });
      await failsWith(
        () => describe({ [MEDIA]: "  " }),
        "photo_description_invalid",
      );
      // Another post's photo is passed over.
      await describe({ [OTHER_MEDIA]: "남의 사진" });
      same(
        (await listed()).map((photo) => [photo.id, photo.alt_text]).sort(),
        [[MEDIA, "잔 모양 세 가지"], [OTHER_MEDIA, null]],
        "the console lists each photo with its words",
      );
      await describe({ [MEDIA]: null });
      same(
        (await listed()).find((photo) => photo.id === MEDIA)?.alt_text,
        null,
        "null clears it",
      );
      await describe({ [MEDIA]: "잔 모양 세 가지" });
    });

    await db.exec(`
      update public.editorial_articles
      set status = 'published', published_at = now() - interval '1 minute'
      where id = '${ARTICLE}';
    `);
    const read = await asRole(
      db,
      "anon",
      null,
      () =>
        call<{ id: string; photos: Photo[] }[]>(
          db,
          "public.soolgyul_get_published_posts()",
        ),
    );
    same(
      read.find((post) => post.id === ARTICLE)?.photos[0]?.alt_text,
      "잔 모양 세 가지",
      "readers get it",
    );
  } finally {
    await db.close();
  }
});
