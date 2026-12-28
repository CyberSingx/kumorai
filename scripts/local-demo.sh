#!/usr/bin/env bash
# The whole life of the collection on a local Anvil chain: deploy, allowlist, public sale, reveal, images, metadata.
# Nothing leaves this computer: the IPFS CID below is a stand-in.
set -euo pipefail
cd "$(dirname "$0")/.."

export RPC_URL=http://127.0.0.1:8545
# Anvil's public test keys. Never use them on a real network.
OWNER=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
ALICE=0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d
ALICE_ADDRESS=0x70997970C51812dc3A010C7d01b50e0d17dc79C8
BOB=0x47e179ec197488593b187f80a00eb0da91f1b9d0b13f8733639f19c30a34926a
STAND_IN_CID=bafybeigdyrzt5sfp7udm7hu76uh7y26nf3efuylqabf3oclgtqy55fbzdi

if cast chain-id --rpc-url "$RPC_URL" >/dev/null 2>&1; then
    echo "Something is already listening on $RPC_URL, stop it first." >&2
    exit 1
fi
anvil --silent &
ANVIL=$!
trap 'kill $ANVIL' EXIT
until cast chain-id --rpc-url "$RPC_URL" >/dev/null 2>&1; do sleep 0.2; done

step() { printf '\n== %s\n' "$1"; }
owner() { forge script script/Manage.s.sol --sig "$@" --rpc-url "$RPC_URL" --private-key $OWNER --broadcast >/dev/null; }

step "Deploy (sale closed, rarity table locked)"
forge script script/Deploy.s.sol --rpc-url "$RPC_URL" --private-key $OWNER --broadcast >/dev/null
NFT=$(node -p 'require("./deployments/31337.json").nft')
DRAWER=$(node -p 'require("./deployments/31337.json").drawer')
echo "Kumorai $NFT, TraitDrawer $DRAWER"

step "Allowlist sale: Alice buys 2"
node scripts/allowlist.mjs
owner "openAllowlist()"
PROOF=$(node -p "'[' + require('./build/allowlist.json').proofs['$ALICE_ADDRESS'].join(',') + ']'")
cast send "$NFT" "allowlistMint(uint256,bytes32[])" 2 "$PROOF" --value 0.1ether --private-key $ALICE --rpc-url "$RPC_URL" >/dev/null

step "Public sale: Bob buys 5, Alice 3 more"
owner "openPublic()"
cast send "$NFT" "publicMint(uint256)" 5 --value 0.25ether --private-key $BOB --rpc-url "$RPC_URL" >/dev/null
cast send "$NFT" "publicMint(uint256)" 3 --value 0.15ether --private-key $ALICE --rpc-url "$RPC_URL" >/dev/null
echo "token 1 before the reveal: $(cast call "$NFT" "tokenURI(uint256)(string)" 1 --rpc-url "$RPC_URL")"

step "End the sale and reveal"
owner "endSale()"
owner "requestReveal()"
owner "fulfillLocal(uint256)" 1
echo "seed: $(cast call "$DRAWER" "seed()(uint256)" --rpc-url "$RPC_URL")"

step "Compose images and metadata"
node scripts/placeholder-layers.mjs
node scripts/compose.mjs
node scripts/metadata.mjs reveal $STAND_IN_CID

step "Publish, freeze, withdraw"
owner "setBaseURI(string)" "ipfs://$STAND_IN_CID/"
owner "freezeMetadata()"
owner "withdraw()"
echo "token 1 after the reveal: $(cast call "$NFT" "tokenURI(uint256)(string)" 1 --rpc-url "$RPC_URL")"
echo "traits of token 1 on chain:"
cast call "$NFT" "traitsOf(uint256)(string[],string[])" 1 --rpc-url "$RPC_URL"
