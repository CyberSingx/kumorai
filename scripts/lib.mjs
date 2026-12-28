import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { createPublicClient, http, parseAbi } from "viem";

export const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
export const LAYERS = path.join(ROOT, "assets/layers");
export const BUILD = path.join(ROOT, "build");

export const readJson = (file) => JSON.parse(readFileSync(path.join(ROOT, file), "utf8"));

/** Categories in drawing order, back to front. The contracts are loaded from the same file. */
export const categories = () => readJson("config/traits.json").categories;

export const layerFile = (category, option) => path.join(LAYERS, category.folder, option.file);

export function fail(message) {
  console.error(`Error: ${message}`);
  process.exit(1);
}

const nftAbi = parseAbi(["function totalSupply() view returns (uint256)", "function name() view returns (string)"]);
const drawerAbi = parseAbi([
  "function revealed() view returns (bool)",
  "function drawRange(uint256 firstTokenId, uint256 count) view returns (uint8[][])",
]);

/** Read the drawn traits of every minted token. Entry i belongs to token i + 1. */
export async function readDraws() {
  const client = createPublicClient({ transport: http(process.env.RPC_URL ?? "http://127.0.0.1:8545") });
  const file = `deployments/${await client.getChainId()}.json`;
  if (!existsSync(path.join(ROOT, file))) fail(`${file} not found, deploy first`);
  const { nft, drawer } = readJson(file);

  if (!(await client.readContract({ address: drawer, abi: drawerAbi, functionName: "revealed" }))) {
    fail("the collection is not revealed yet");
  }
  const supply = await client.readContract({ address: nft, abi: nftAbi, functionName: "totalSupply" });
  const name = await client.readContract({ address: nft, abi: nftAbi, functionName: "name" });

  const draws = [];
  const batch = 100n;
  for (let first = 1n; first <= supply; first += batch) {
    const left = supply - first + 1n;
    const args = [first, left < batch ? left : batch];
    draws.push(...(await client.readContract({ address: drawer, abi: drawerAbi, functionName: "drawRange", args })));
  }
  return { name, draws };
}
