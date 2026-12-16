import { assertRejects, same as assertEquals } from "../helpers/assert.ts";
import {
  myPhoto,
  photoUpload,
  setMyPhoto,
  withPhotos,
} from "../../_shared/friends/profile.ts";
import type { FriendStore } from "../../_shared/friends/store.ts";
import { QUIET_STORE } from "./fakes.ts";

const ME = "11111111-1111-4111-8111-111111111111";
const SHA = "a".repeat(64);
const OTHER_SHA = "b".repeat(64);

/** A store keeping one member's photo, with the files uploaded so far. */
function photoStore(kept: string | null, uploaded: string[]) {
  const removed: string[] = [];
  const state = { kept };
  const store = {
    ...QUIET_STORE,
    photoOf: () => Promise.resolve(state.kept),
    setPhoto: (_: string, path: string | null) => {
      state.kept = path;
      return Promise.resolve();
    },
    photoStored: (path: string) => Promise.resolve(uploaded.includes(path)),
    removePhoto: (path: string) => {
      removed.push(path);
      return Promise.resolve();
    },
  } as unknown as FriendStore;
  return { store, state, removed };
}

Deno.test("profile photo: the upload goes to the member's own folder, named by its content", async () => {
  assertEquals(photoUpload(ME, { sha256: SHA, format: "jpg" }), {
    photo: `${ME}/${SHA}.jpg`,
    upload_url: `/storage/v1/object/soolgyul-profile/${ME}/${SHA}.jpg`,
  });
  for (
    const body of [{ sha256: "x", format: "jpg" }, {
      sha256: SHA,
      format: "gif",
    }, {}]
  ) {
    await assertRejects(() => photoUpload(ME, body), "photo_invalid");
  }
});

Deno.test("profile photo: a new one replaces the old, which is removed; none clears it", async () => {
  const { store, state, removed } = photoStore(`${ME}/${OTHER_SHA}.png`, [
    `${ME}/${SHA}.jpg`,
  ]);
  assertEquals(await setMyPhoto(store, ME, { photo: `${ME}/${SHA}.jpg` }), {
    photo_url: `https://example.test/${ME}/${SHA}.jpg`,
  });
  assertEquals(removed, [`${ME}/${OTHER_SHA}.png`]);
  assertEquals(await myPhoto(store, ME), {
    photo_url: `https://example.test/${ME}/${SHA}.jpg`,
  });
  assertEquals(await setMyPhoto(store, ME, { photo: null }), {
    photo_url: null,
  });
  assertEquals(state.kept, null);
  assertEquals(removed.length, 2);
});

Deno.test("profile photo: someone else's file, or one never uploaded, is refused", async () => {
  const { store, state } = photoStore(null, []);
  const stranger = "22222222-2222-4222-8222-222222222222";
  await assertRejects(
    () => setMyPhoto(store, ME, { photo: `${stranger}/${SHA}.jpg` }),
    "photo_invalid",
  );
  await assertRejects(
    () => setMyPhoto(store, ME, { photo: `${ME}/${SHA}.jpg` }),
    "photo_upload_not_found",
  );
  assertEquals(state.kept, null);
});

Deno.test("profile photo: a list of friends carries the photos of those who set one", async () => {
  const store = {
    photos: () => Promise.resolve(new Map([["a", "https://example.test/a"]])),
  };
  assertEquals(
    await withPhotos(store, [{ id: "a", name: "도윤" }, {
      id: "b",
      name: "하린",
    }]),
    [
      { id: "a", name: "도윤", photo_url: "https://example.test/a" },
      { id: "b", name: "하린" },
    ],
  );
});
