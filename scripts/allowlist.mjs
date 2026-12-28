// Build the allowlist Merkle tree: config/allowlist.txt -> build/allowlist.json (root and one proof per wallet).
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { StandardMerkleTree } from "@openzeppelin/merkle-tree";
import { getAddress, isAddress } from "viem";
import { BUILD, ROOT, fail } from "./lib.mjs";

const lines = readFileSync(path.join(ROOT, "config/allowlist.txt"), "utf8")
  .split("\n")
  .map((line) => line.replace(/#.*/, "").trim())
  .filter(Boolean);

const invalid = lines.filter((line) => !isAddress(line));
if (invalid.length) fail(`not valid addresses: ${invalid.join(", ")}`);
const wallets = [...new Set(lines.map((line) => getAddress(line)))];
if (!wallets.length) fail("config/allowlist.txt is empty");

const tree = StandardMerkleTree.of(wallets.map((wallet) => [wallet]), ["address"]);
const proofs = Object.fromEntries(wallets.map((wallet) => [wallet, tree.getProof([wallet])]));

mkdirSync(BUILD, { recursive: true });
writeFileSync(path.join(BUILD, "allowlist.json"), JSON.stringify({ root: tree.root, proofs }, null, 2));
console.log(`${wallets.length} wallets, root ${tree.root}`);
