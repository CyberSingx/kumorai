// Upload a file or a flat folder to IPFS through Pinata and print its CID.
//   PINATA_JWT=... node scripts/upload.mjs build/images
import { openAsBlob, readdirSync, statSync } from "node:fs";
import path from "node:path";
import { fail } from "./lib.mjs";

const target = process.argv[2];
if (!target) fail("usage: upload.mjs <file or folder>");
if (!process.env.PINATA_JWT) fail("PINATA_JWT is not set");

const api = process.env.PINATA_API_URL ?? "https://api.pinata.cloud";
const name = path.basename(path.resolve(target));
const isFolder = statSync(target).isDirectory();
const files = isFolder ? readdirSync(target).filter((file) => !file.startsWith(".")) : [name];

const form = new FormData();
for (const file of files) {
  const blob = await openAsBlob(isFolder ? path.join(target, file) : target);
  // Pinata turns the shared "<folder>/" prefix into one IPFS directory.
  form.append("file", blob, isFolder ? `${name}/${file}` : file);
}
form.append("pinataMetadata", JSON.stringify({ name }));
form.append("pinataOptions", JSON.stringify({ cidVersion: 1 }));

const response = await fetch(`${api}/pinning/pinFileToIPFS`, {
  method: "POST",
  headers: { Authorization: `Bearer ${process.env.PINATA_JWT}` },
  body: form,
});
if (!response.ok) fail(`Pinata answered ${response.status}: ${await response.text()}`);
const { IpfsHash } = await response.json();
console.log(IpfsHash);
