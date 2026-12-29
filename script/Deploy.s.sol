// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Script, console} from "forge-std/Script.sol";
import {VmSafe} from "forge-std/Vm.sol";
import {Kumorai} from "../src/Kumorai.sol";
import {TraitDrawer} from "../src/TraitDrawer.sol";
import {LocalVRFCoordinator} from "./LocalVRFCoordinator.sol";
import {TraitTable} from "./TraitTable.sol";

/// @notice Deploys both contracts, loads the rarity table and locks it. The sale stays closed.
/// @dev All sale settings come from environment variables, see .env.example.
contract Deploy is Script {
    uint256 private constant LOCAL = 31337;
    uint256 private constant SEPOLIA = 11155111;
    uint256 private constant ARBITRUM_SEPOLIA = 421614;

    // https://docs.chain.link/vrf/v2-5/supported-networks
    address private constant SEPOLIA_COORDINATOR = 0x9DdfaCa8183c41ad55329BdeeD9F6A8d53168B1B;
    bytes32 private constant SEPOLIA_KEY_HASH = 0x787d74caea10b2b357790d5b5247c2f63d1d91572a9846f780606e4d953677ae;
    address private constant ARBITRUM_SEPOLIA_COORDINATOR = 0x5CE8D5A2BC84beb22a398CCA51996F7930313D61;
    bytes32 private constant ARBITRUM_SEPOLIA_KEY_HASH =
        0x1770bdc7eec7771f7ba4ffd640f34260d7f095b79c92d34a5b2551d6f6cfd2be;

    error UnsupportedChain(uint256 chainId);

    function run() external returns (Kumorai nft, TraitDrawer drawer) {
        vm.startBroadcast();
        (, address deployer,) = vm.readCallers();

        (address coordinator, TraitDrawer.VRFConfig memory vrf) = _network();
        drawer = new TraitDrawer(deployer, coordinator, vrf);
        TraitTable.load(drawer);

        nft = new Kumorai(
            vm.envOr("NFT_NAME", string("Kumorai")),
            vm.envOr("NFT_SYMBOL", string("KUMO")),
            deployer,
            address(drawer),
            Kumorai.SaleConfig({
                maxSupply: vm.envOr("MAX_SUPPLY", uint256(10_000)),
                maxPerWallet: vm.envOr("MAX_PER_WALLET", uint256(5)),
                allowlistPrice: vm.envOr("ALLOWLIST_PRICE_WEI", uint256(0.05 ether)),
                publicPrice: vm.envOr("PUBLIC_PRICE_WEI", uint256(0.05 ether))
            }),
            vm.envOr("ROYALTY_RECEIVER", deployer),
            // forge-lint: disable-next-line(unsafe-typecast)
            uint96(vm.envOr("ROYALTY_BPS", uint256(500))),
            block.chainid == LOCAL ? vm.envOr("BOX_URI", string("ipfs://box/box.json")) : vm.envString("BOX_URI")
        );

        drawer.setNFT(address(nft));
        drawer.lockTable();
        if (block.chainid == LOCAL) {
            LocalVRFCoordinator(coordinator).addConsumer(vrf.subscriptionId, address(drawer));
        }
        vm.stopBroadcast();

        console.log("Kumorai:", address(nft));
        console.log("TraitDrawer:", address(drawer));
        if (block.chainid != LOCAL) {
            console.log("Next: add the TraitDrawer as a consumer of your VRF subscription.");
        }
        if (vm.isContext(VmSafe.ForgeContext.ScriptBroadcast)) _save(address(nft), address(drawer), coordinator);
    }

    function _network() private returns (address coordinator, TraitDrawer.VRFConfig memory vrf) {
        if (block.chainid == SEPOLIA) return (SEPOLIA_COORDINATOR, _vrfConfig(SEPOLIA_KEY_HASH));
        if (block.chainid == ARBITRUM_SEPOLIA) {
            return (ARBITRUM_SEPOLIA_COORDINATOR, _vrfConfig(ARBITRUM_SEPOLIA_KEY_HASH));
        }
        if (block.chainid != LOCAL) revert UnsupportedChain(block.chainid);

        LocalVRFCoordinator mock = new LocalVRFCoordinator();
        return (
            address(mock),
            TraitDrawer.VRFConfig({
                subscriptionId: mock.SUBSCRIPTION_ID(), keyHash: bytes32(uint256(1)), nativePayment: false
            })
        );
    }

    function _vrfConfig(bytes32 keyHash) private view returns (TraitDrawer.VRFConfig memory) {
        return TraitDrawer.VRFConfig({
            subscriptionId: vm.envUint("VRF_SUBSCRIPTION_ID"),
            keyHash: keyHash,
            nativePayment: vm.envOr("VRF_NATIVE_PAYMENT", false)
        });
    }

    function _save(address nft, address drawer, address coordinator) private {
        string memory key = "deployment";
        vm.serializeAddress(key, "nft", nft);
        vm.serializeAddress(key, "drawer", drawer);
        string memory json = vm.serializeAddress(key, "coordinator", coordinator);
        vm.writeJson(json, string.concat("deployments/", vm.toString(block.chainid), ".json"));
    }
}
