// Packs the JSON the Edge Functions import, in a deploy copy of the repo
// (never the checkout itself): every `import x from "….json" with { type:
// "json" }` outside _tests is pointed at a module beside the file that holds
// it gzipped and parses it when the function boots. The dictionary is ~4 MB
// as written and ~0.8 MB packed, under the 5 MB a function's upload may be.
// The JSON files stay where they are, so the tests still read them.
//
//   deno run --allow-read --allow-write tools/functions/pack_json.ts <copy>/supabase/functions

const JSON_IMPORT =
  /import\s+(\w+)\s+from\s+"([^"]+\.json)"\s+with\s*\{\s*type:\s*"json",?\s*\};/g;

/** [source] with each JSON import pointed at its packed module. */
export function rewriteJsonImports(source: string): {
  source: string;
  json: string[];
} {
  const json: string[] = [];
  const rewritten = source.replace(JSON_IMPORT, (_, name, path) => {
    json.push(path);
    return `import ${name} from "${path}.gz.ts";`;
  });
  return { source: rewritten, json };
}

/** A module whose default export is [text] parsed, carried gzipped. */
export async function packedModule(
  text: string,
  from: string,
): Promise<string> {
  const zipped = new Uint8Array(
    await new Response(
      new Blob([new TextEncoder().encode(text)]).stream().pipeThrough(
        new CompressionStream("gzip"),
      ),
    ).arrayBuffer(),
  );
  let binary = "";
  for (let i = 0; i < zipped.length; i += 0x8000) {
    binary += String.fromCharCode(...zipped.subarray(i, i + 0x8000));
  }
  return `// ${from}, packed for deployment by tools/functions/pack_json.ts.
const packed = "${btoa(binary)}";
const binary = atob(packed);
const bytes = new Uint8Array(binary.length);
for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
const text = await new Response(
  new Blob([bytes]).stream().pipeThrough(new DecompressionStream("gzip")),
).text();
// deno-lint-ignore no-explicit-any
const parsed: any = JSON.parse(text);
export default parsed;
`;
}

async function* tsFiles(dir: string): AsyncGenerator<string> {
  for await (const entry of Deno.readDir(dir)) {
    const path = `${dir}/${entry.name}`;
    if (entry.isDirectory && entry.name !== "_tests") yield* tsFiles(path);
    else if (entry.isFile && entry.name.endsWith(".ts")) yield path;
  }
}

/** Packs every JSON import under [functions]; returns the JSON files packed. */
export async function packFunctions(functions: string): Promise<string[]> {
  const packed = new Set<string>();
  for await (const file of tsFiles(await Deno.realPath(functions))) {
    const { source, json } = rewriteJsonImports(await Deno.readTextFile(file));
    if (json.length === 0) continue;
    await Deno.writeTextFile(file, source);
    const dir = file.slice(0, file.lastIndexOf("/"));
    for (const relative of json) {
      const target = new URL(relative, `file://${dir}/`).pathname;
      if (packed.has(target)) continue;
      packed.add(target);
      const text = JSON.stringify(JSON.parse(await Deno.readTextFile(target)));
      await Deno.writeTextFile(
        `${target}.gz.ts`,
        await packedModule(text, target.split("/").pop()!),
      );
    }
  }
  return [...packed].sort();
}

if (import.meta.main) {
  const [functions] = Deno.args;
  if (!functions) {
    throw new Error("usage: pack_json.ts <copy>/supabase/functions");
  }
  for (const file of await packFunctions(functions)) {
    console.log("packed", file);
  }
}
