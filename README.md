# Kumorai

**Only when the clouds part do we see each other.**

The Kumorai are little tomatoes growing above the clouds. Each has its own leaves, clothes and belongings, but until the clouds part, no one can see anyone else. Every blind box holds one Kumorai. When the sale ends, the clouds clear in a single moment and everyone appears together.

The name comes from *kumo*, the Japanese word for cloud. The symbol is `KUMO`, and the collection is capped at 10,000.

> Status: in development, not yet deployed to any public network. Trait rarities may still change before deployment.

![Six sample Kumorai](assets/preview.png)

## How it works

A blind box in the style of early Web3: an allowlist sale, then a public sale, then one Chainlink VRF random number that opens every box at once. Like Azuki, each NFT is made up of several traits, here from 7 categories. The contract draws the traits. Scripts compose the images from the on-chain result and store them on IPFS.

## Structure

| Path | Purpose |
| --- | --- |
| `src/Kumorai.sol` | Main contract: ERC721A, allowlist and public sale, reveal, metadata, royalties, withdrawals |
| `src/TraitDrawer.sol` | Companion contract: rarity table, randomness, trait draw |
| `script/Deploy.s.sol` | Deploys both contracts, then writes and locks the rarity table |
| `script/Manage.s.sol` | Every step after deployment |
| `test/` | Unit, fuzz, invariant and deployment tests |
| `config/traits.json` | Traits, rarities and layer file names, shared by the contracts and scripts |
| `config/allowlist.txt` | Allowlisted addresses, currently Anvil's public test accounts |
| `assets/` | Trait layers, box cover and preview image |
| `scripts/` | Allowlist, layer drawing, image composition, metadata, upload, local demo |

## Quick start

You need [Foundry](https://getfoundry.sh) and Node.js 20 or later.

```bash
npm install
forge test
npm run demo   # runs the whole flow on a local chain, images end up in build/images
```

## Rules

- **Phases**: the sale can move freely between closed, allowlist and public. After `endSale`, minting is over and cannot be reopened.
- **Wallet limit**: each wallet's limit covers both phases combined. Transferring an NFT away does not restore the allowance.
- **Draw**: the result for each category is `keccak256(seed, tokenId, categoryIndex) % 10000`, mapped to an option by weight. Anyone can check an image against `traitsOf(tokenId)`.
- **Duplicates**: two NFTs may have the same combination. With the current rarity table, about 22 matching pairs are expected among 10,000 NFTs.

## Fairness

- The sale can only open once the rarity table is locked, and randomness can only be requested once the total supply is fixed.
- The first random number to arrive is final. A request can only be retried after 25 hours without a response, because an underfunded VRF request expires after 24 hours.
- Chainlink's `VRFConsumerBaseV2Plus` is deliberately not used: it lets the contract owner change the source of randomness, which amounts to choosing the result. Here the source cannot be changed. The trade-off is that if Chainlink replaces its coordinator contract, this contract cannot migrate to the new one.
- `setBaseURI` can still be changed until the metadata is frozen, so call `freezeMetadata` soon after checking the images.

The contracts have not been audited by a third party. Get an audit before deploying to mainnet.

## Deploying to Sepolia

1. Copy `.env.example` to `.env` and fill it in, then run `set -a; source .env; set +a`. Create and fund a subscription at [vrf.chain.link](https://vrf.chain.link).
2. Store the deployer key in Foundry's encrypted wallet: `cast wallet import deployer --interactive`.
3. Upload the box cover and its metadata, set `BOX_URI=ipfs://<CID>` to the second CID, then load `.env` again:

   ```bash
   npm run upload -- assets/box.png
   npm run metadata -- box <cover CID>
   npm run upload -- build/box/box.json
   ```

4. Deploy. **This step locks the rarity table permanently**, so check `config/traits.json` first:

   ```bash
   forge script script/Deploy.s.sol --rpc-url sepolia --account deployer --broadcast --verify
   ```

5. Every later step uses the same command with a different function name:

   ```bash
   forge script script/Manage.s.sol --sig "addConsumer()" --rpc-url sepolia --account deployer --broadcast
   ```

   | Order | Function | Notes |
   | --- | --- | --- |
   | 1 | `addConsumer()` | Lets the drawer contract use the VRF subscription. Use the subscription owner's account |
   | 2 | `openAllowlist()` | Run `npm run allowlist` first |
   | 3 | `openPublic()` | Starts the public sale. `pause()` can pause it |
   | 4 | `endSale()` | Irreversible |
   | 5 | `requestReveal()` | Wait a few minutes. The random number is written automatically |
   | 6 | `setBaseURI(string)` | Compose the images first (step 6 below). The argument is `"ipfs://<metadata CID>/"`, including the trailing `/` |
   | 7 | `freezeMetadata()` | Irreversible |
   | 8 | `withdraw()` | Sends the proceeds to the contract owner |

6. Once the random number has arrived, compose the images:

   ```bash
   RPC_URL=$SEPOLIA_RPC_URL npm run compose
   npm run upload -- build/images
   npm run metadata -- reveal <images CID>
   npm run upload -- build/metadata
   ```

Allowlisted users must include their own proof when minting. Proofs are under `proofs` in `build/allowlist.json`.

## Artwork

The 70 layers, ten for each of the seven categories, are drawn as vector shapes in `scripts/draw-layers.mjs` and rendered to 1000 × 1000 PNGs in `assets/layers`. The order of `categories` in `config/traits.json` is the stacking order, back to front.

After changing a drawing, run `npm run layers -- --force` to render everything again. Without `--force`, existing files are kept. To use art made elsewhere, save it as `assets/layers/<folder>/<file>`, with the same dimensions as the other layers and transparent wherever nothing is drawn (the background excepted).

Add or remove traits and change rarities before deploying. The weights in each category must add up to 10000.
