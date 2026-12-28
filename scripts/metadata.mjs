// Write metadata JSON once the images are on IPFS.
//   node scripts/metadata.mjs box <image CID>      -> build/box/box.json (before the sale)
//   node scripts/metadata.mjs reveal <images CID>  -> build/metadata/<id>.json (after compose)
import { existsSync, mkdirSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { BUILD, categories, fail, readJson } from "./lib.mjs";

const [mode, cid] = process.argv.slice(2);
if (!["box", "reveal"].includes(mode) || !/^[A-Za-z0-9]{46,}$/.test(cid ?? "")) {
  fail("usage: metadata.mjs box|reveal <CID>");
}

function emptyDirectory(name) {
  const directory = path.join(BUILD, name);
  rmSync(directory, { recursive: true, force: true });
  mkdirSync(directory, { recursive: true });
  return directory;
}

const write = (file, value) => writeFileSync(file, JSON.stringify(value, null, 2));

if (mode === "box") {
  const file = path.join(emptyDirectory("box"), "box.json");
  write(file, { name: "Kumorai (Unrevealed)", description: "Still behind the clouds. Every Kumorai is revealed at the same moment, after the sale ends.", image: `ipfs://${cid}` });
  console.log("wrote build/box/box.json");
} else {
  if (!existsSync(path.join(BUILD, "draws.json"))) fail("run compose first");
  const { name, draws } = readJson("build/draws.json");
  const table = categories();
  const directory = emptyDirectory("metadata");
  draws.forEach((draw, index) => {
    const id = index + 1;
    write(path.join(directory, `${id}.json`), {
      name: `${name} #${id}`,
      description: "One of the Kumorai, the little tomatoes who grow above the clouds. Traits drawn on chain.",
      image: `ipfs://${cid}/${id}.png`,
      attributes: draw.map((option, category) => ({
        trait_type: table[category].name,
        value: table[category].options[option].name,
      })),
    });
  });
  console.log(`${draws.length} files in build/metadata`);
}
