#!/usr/bin/env bash
# The whole life of the collection on a testnet: deploy, allowlist and public sale, real VRF reveal, images.
# Works on Sepolia (0.2 test ETH) and Arbitrum Sepolia (0.16), chosen by TESTNET_RPC_URL. Most of it comes back.
# Needs a filled-in .env and a Foundry keystore account named "deployer". Safe to run again after a failure.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.foundry/bin:$PATH"

[ -f .env ] || { echo "Create .env from .env.example first." >&2; exit 1; }
set -a; source .env; set +a
: "${TESTNET_RPC_URL:?set it in .env}" "${DEPLOYER:?set the deployer address in .env}"
IMAGE_HOST=${IMAGE_HOST:-ipfs}
case $IMAGE_HOST in
    ipfs) : "${PINATA_JWT:?set it in .env, or set IMAGE_HOST=github}" ;;
    github) ;;
    *) echo "IMAGE_HOST must be ipfs or github." >&2; exit 1 ;;
esac
export RPC_URL=$TESTNET_RPC_URL VRF_NATIVE_PAYMENT=true

CHAIN=$(cast chain-id --rpc-url "$RPC_URL")
case $CHAIN in
    11155111) COORDINATOR=0x9DdfaCa8183c41ad55329BdeeD9F6A8d53168B1B MINIMUM=0.195 EXPLORER=https://sepolia.etherscan.io ;;
    421614) COORDINATOR=0x5CE8D5A2BC84beb22a398CCA51996F7930313D61 MINIMUM=0.16 EXPLORER=https://sepolia.arbiscan.io ;;
    *) echo "TESTNET_RPC_URL is neither Sepolia nor Arbitrum Sepolia." >&2; exit 1 ;;
esac
RECORD=deployments/$CHAIN.json
STATE=build/testnet/$CHAIN
GITHUB=https://raw.githubusercontent.com/CyberSingx/kumorai/main
SHOWCASE=showcase/$CHAIN
mkdir -p "$STATE"

SIGN=(--account deployer)
# Optional, for a throwaway testnet wallet: read the password from a file instead of asking.
if [ -n "${DEPLOYER_PASSWORD_FILE:-}" ]; then SIGN+=(--password-file "$DEPLOYER_PASSWORD_FILE"); fi
# Only for trying this script on a local fork, where Anvil signs for its own accounts.
if [ -n "${FORK_TEST:-}" ]; then SIGN=(--unlocked); fi

step() { printf '\n== %s\n' "$1"; }
read_chain() { cast call "$1" "$2" --rpc-url "$RPC_URL"; }
send() { cast send "$@" --from "$DEPLOYER" "${SIGN[@]}" --rpc-url "$RPC_URL" --json; }
rehearse() { forge script script/Rehearsal.s.sol --sig "$@" --rpc-url "$RPC_URL" --sender "$DEPLOYER" "${SIGN[@]}" --broadcast --slow; }
field() { node -p "require('./$RECORD').$1"; }
deployed() {
    [ -f "$RECORD" ] && [ "$(cast code "$(field drawer)" --rpc-url "$RPC_URL")" != 0x ] \
        && [ "$(read_chain "$(field drawer)" "locked()(bool)")" = true ]
}

echo "Chain $CHAIN, images on $IMAGE_HOST"
echo "Deployer $DEPLOYER holds $(cast balance "$DEPLOYER" --ether --rpc-url "$RPC_URL") test ETH"

if ! deployed; then
    [ "$(node -p "BigInt('$(cast balance "$DEPLOYER" --rpc-url "$RPC_URL")') >= $(cast to-wei "$MINIMUM")n")" = true ] \
        || { echo "At least $MINIMUM test ETH is needed; most of it comes back at the end." >&2; exit 1; }

    step "Metadata of the closed box"
    if [ "$IMAGE_HOST" = github ]; then
        # Small enough to live on chain. Only the picture is hosted.
        node scripts/metadata.mjs box "$GITHUB/assets/box.png"
        BOX_URI="data:application/json;base64,$(base64 < build/box/box.json | tr -d '\n')"
    else
        if [ ! -s "$STATE/box-cid" ]; then
            COVER=$(node scripts/upload.mjs assets/box.png)
            node scripts/metadata.mjs box "$COVER"
            node scripts/upload.mjs build/box/box.json > "$STATE/box-cid.tmp" && mv "$STATE/box-cid.tmp" "$STATE/box-cid"
        fi
        BOX_URI="ipfs://$(cat "$STATE/box-cid")"
    fi
    export BOX_URI
    echo "$BOX_URI"

    step "VRF subscription"
    if [ ! -s "$STATE/subscription" ]; then
        send "$COORDINATOR" "createSubscription()" > "$STATE/create.json"
        # SubscriptionCreated(uint256 indexed subId, address owner)
        node -p "BigInt(require('./$STATE/create.json').logs[0].topics[1]).toString()" > "$STATE/subscription"
    fi
    VRF_SUBSCRIPTION_ID=$(cat "$STATE/subscription"); export VRF_SUBSCRIPTION_ID
    echo "$VRF_SUBSCRIPTION_ID"

    step "Deploy (rarity table locked)"
    forge script script/Deploy.s.sol --rpc-url "$RPC_URL" --sender "$DEPLOYER" "${SIGN[@]}" --broadcast --slow
    deployed || { echo "The deployment is incomplete, see the output above." >&2; exit 1; }
fi
NFT=$(field nft) DRAWER=$(field drawer)
echo "Kumorai $NFT, TraitDrawer $DRAWER"

if [ "$(read_chain "$DRAWER" "lastRequestAt()(uint256)")" = 0 ]; then
    step "Sell 5 and end the sale"
    rehearse "sellAndEnd()"
    step "Request the seed"
    send "$NFT" "requestReveal()" > "$STATE/request.json"
    node -p "require('./$STATE/request.json').transactionHash"
fi

step "Wait for Chainlink"
for _ in $(seq 60); do
    [ "$(read_chain "$DRAWER" "revealed()(bool)")" = true ] && break
    sleep 10
done
[ "$(read_chain "$DRAWER" "revealed()(bool)")" = true ] || { echo "No seed yet. Run this script again later." >&2; exit 1; }
echo "seed: $(read_chain "$DRAWER" "seed()(uint256)")"

if ! cast call "$NFT" "tokenURI(uint256)(string)" 1 --rpc-url "$RPC_URL" | grep -q '/1.json'; then
    step "Images and metadata"
    node scripts/compose.mjs
    if [ "$IMAGE_HOST" = github ]; then
        node scripts/metadata.mjs reveal "$GITHUB/$SHOWCASE/images"
        mkdir -p "$SHOWCASE/images" "$SHOWCASE/metadata"
        cp build/images/*.png "$SHOWCASE/images/"
        cp build/metadata/*.json "$SHOWCASE/metadata/"
        BASE_URI="$GITHUB/$SHOWCASE/metadata/"
        echo "Commit and push $SHOWCASE, the token addresses point there."
    else
        IMAGES=$(node scripts/upload.mjs build/images)
        node scripts/metadata.mjs reveal "$IMAGES"
        BASE_URI="ipfs://$(node scripts/upload.mjs build/metadata)/"
    fi

    step "Publish, and get the unused VRF balance back"
    rehearse "publishAndClose(string)" "$BASE_URI"
fi

step "Done"
echo "token 1: $(cast call "$NFT" "tokenURI(uint256)(string)" 1 --rpc-url "$RPC_URL")"
cast call "$NFT" "traitsOf(uint256)(string[],string[])" 1 --rpc-url "$RPC_URL"
echo "$EXPLORER/address/$NFT"
