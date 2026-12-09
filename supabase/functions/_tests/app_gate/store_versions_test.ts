// The stores' answers: one version read, anything else none.
import {
  appStoreVersion,
  playVersion,
} from "../../../../tools/app_gate/store_versions.ts";
import { same } from "../helpers/assert.ts";

Deno.test("app store: the one app's version", () => {
  same(appStoreVersion({ results: [{ version: "1.1.3" }] }), "1.1.3");
  same(appStoreVersion({ results: [] }), null);
  same(appStoreVersion({ results: [{ version: "1.1" }] }), null);
  same(
    appStoreVersion({ results: [{ version: "1.1.3" }, { version: "2.0.0" }] }),
    null,
  );
  same(appStoreVersion(null), null);
});

Deno.test("play: the version written once in the page's data", () => {
  same(playVersion('x,[[["1.1.0"]],y,[[["1.1.0"]]'), "1.1.0");
  same(playVersion("<html>기기에 따라 다름</html>"), null);
  same(playVersion('[[["1.1.0"]],[[["1.2.0"]]'), null);
  same(playVersion('[[["1.1"]]'), null);
});
