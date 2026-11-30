// The deploy copy's JSON is carried gzipped: its imports point at the packed
// modules, and a packed module gives back what the file held.
import {
  packedModule,
  rewriteJsonImports,
} from "../../../../tools/functions/pack_json.ts";
import { same } from "../helpers/assert.ts";

Deno.test("pack: a JSON import, on one line or several, points at its packed module", () => {
  const { source, json } = rewriteJsonImports(
    `import wine from "../../catalog/dictionary/wine.json" with {
  type: "json",
};
import contract from "./contract.json" with { type: "json" };
import { other } from "./other.ts";
`,
  );
  same(json, ["../../catalog/dictionary/wine.json", "./contract.json"]);
  same(
    source,
    `import wine from "../../catalog/dictionary/wine.json.gz.ts";
import contract from "./contract.json.gz.ts";
import { other } from "./other.ts";
`,
  );
});

Deno.test("pack: a packed module gives back what the file held", async () => {
  const held = {
    key: "wine",
    styles: [{ ko: "보르도 좌안 레드", levels: { acidity: 3, body: null } }],
    long: "체리 향".repeat(50_000),
  };
  const module = await packedModule(JSON.stringify(held), "wine.json");
  if (module.length > JSON.stringify(held).length / 10) {
    throw new Error(`not packed: ${module.length} characters`);
  }
  const url = `data:application/typescript;base64,${
    btoa(String.fromCharCode(...new TextEncoder().encode(module)))
  }`;
  same((await import(url)).default, held);
});
