// After the reveal: read every token's traits from the chain and stack the layers into build/images/<id>.png.
import { existsSync, mkdirSync, rmSync, writeFileSync } from "node:fs";
import { availableParallelism } from "node:os";
import path from "node:path";
import sharp from "sharp";
import { BUILD, categories, fail, layerFile, readDraws } from "./lib.mjs";

const table = categories();
const missing = table.flatMap((c) => c.options.map((o) => layerFile(c, o))).filter((file) => !existsSync(file));
if (missing.length) fail(`missing layers:\n  ${missing.join("\n  ")}`);

// Decode each layer once; every image reuses the pixels.
const layers = await Promise.all(
  table.map((c) =>
    Promise.all(
      c.options.map(async (o) => {
        const { data, info } = await sharp(layerFile(c, o)).toColourspace("srgb").ensureAlpha().raw().toBuffer({ resolveWithObject: true });
        return { data, info, file: layerFile(c, o) };
      }),
    ),
  ),
);
const { width, height } = layers[0][0].info;
const odd = layers.flat().filter(({ info }) => info.width !== width || info.height !== height);
if (odd.length) fail(`every layer must be ${width}x${height}:\n  ${odd.map((l) => l.file).join("\n  ")}`);

const { name, draws } = await readDraws();
const directory = path.join(BUILD, "images");
rmSync(directory, { recursive: true, force: true });
mkdirSync(directory, { recursive: true });

const raw = { width, height, channels: 4 };
async function compose(tokenId, draw) {
  const [base, ...rest] = draw.map((option, category) => layers[category][option].data);
  await sharp(base, { raw })
    .composite(rest.map((input) => ({ input, raw })))
    .png()
    .toFile(path.join(directory, `${tokenId}.png`));
}

let next = 0;
await Promise.all(
  Array.from({ length: availableParallelism() }, async () => {
    while (next < draws.length) {
      const index = next++;
      await compose(index + 1, draws[index]);
    }
  }),
);

// metadata.mjs reads this, so images and metadata always describe the same draw.
writeFileSync(path.join(BUILD, "draws.json"), JSON.stringify({ name, draws }));
const distinct = new Set(draws.map(String)).size;
console.log(`${draws.length} images in build/images, ${distinct} distinct combinations`);
