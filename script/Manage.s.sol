// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Script, console} from "forge-std/Script.sol";
import {VRFCoordinatorV2_5Mock} from "@chainlink/contracts/src/v0.8/vrf/mocks/VRFCoordinatorV2_5Mock.sol";
import {IVRFSubscriptionV2Plus} from "@chainlink/contracts/src/v0.8/vrf/interfaces/IVRFSubscriptionV2Plus.sol";
import {Kumorai} from "../src/Kumorai.sol";
import {TraitDrawer} from "../src/TraitDrawer.sol";

/// @notice Owner operations, one function per step. Run with `--sig "<function>()"`.
/// @dev Addresses come from deployments/<chain id>.json, written by Deploy.
contract Manage is Script {
    Kumorai internal nft;
    TraitDrawer internal drawer;

    function setUp() public {
        string memory json = vm.readFile(string.concat("deployments/", vm.toString(block.chainid), ".json"));
        nft = Kumorai(vm.parseJsonAddress(json, ".nft"));
        drawer = TraitDrawer(vm.parseJsonAddress(json, ".drawer"));
    }

    modifier broadcast() {
        vm.startBroadcast();
        _;
        vm.stopBroadcast();
    }

    /// @notice Let the drawer use the VRF subscription. The caller must own the subscription.
    function addConsumer() external broadcast {
        (uint256 subscriptionId,,) = drawer.vrfConfig();
        IVRFSubscriptionV2Plus(address(drawer.coordinator())).addConsumer(subscriptionId, address(drawer));
    }

    /// @notice Store the root from build/allowlist.json and open the allowlist sale.
    function openAllowlist() external broadcast {
        nft.setAllowlistRoot(vm.parseJsonBytes32(vm.readFile("build/allowlist.json"), ".root"));
        nft.setPhase(Kumorai.Phase.Allowlist);
    }

    function openPublic() external broadcast {
        nft.setPhase(Kumorai.Phase.Public);
    }

    function pause() external broadcast {
        nft.setPhase(Kumorai.Phase.Closed);
    }

    /// @notice Irreversible: no more minting after this.
    function endSale() external broadcast {
        nft.endSale();
    }

    function requestReveal() external broadcast {
        console.log("VRF request id:", nft.requestReveal());
    }

    /// @notice Local chain only: play the part of the Chainlink node.
    function fulfillLocal(uint256 requestId) external broadcast {
        require(block.chainid == 31337, "local chain only");
        VRFCoordinatorV2_5Mock(address(drawer.coordinator())).fulfillRandomWords(requestId, address(drawer));
    }

    function setBaseURI(string calldata baseURI) external broadcast {
        nft.setBaseURI(baseURI);
    }

    /// @notice Irreversible: the metadata can never change after this.
    function freezeMetadata() external broadcast {
        nft.freezeMetadata();
    }

    function withdraw() external broadcast {
        nft.withdraw();
    }
}
