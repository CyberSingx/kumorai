// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {IVRFSubscriptionV2Plus} from "@chainlink/contracts/src/v0.8/vrf/interfaces/IVRFSubscriptionV2Plus.sol";
import {Kumorai} from "../src/Kumorai.sol";
import {Manage} from "./Manage.s.sol";

/// @notice Testnet only: play a whole sale from the deployer's wallet. Used by scripts/testnet.sh.
/// @dev Every step checks the chain first, so a run that stopped halfway can be repeated.
contract Rehearsal is Manage {
    uint256 private constant ALLOWLIST_MINTS = 2;
    uint256 private constant TOTAL_MINTS = 5;
    uint256 private constant ARBITRUM_SEPOLIA = 421614;

    modifier testnetOnly() {
        require(block.chainid == 11155111 || block.chainid == ARBITRUM_SEPOLIA, "testnet only");
        _;
    }

    /// @notice Sell five in both phases, take the money out, fund the VRF subscription, end the sale.
    /// @dev testnet.sh sends the reveal request afterwards.
    function sellAndEnd() external testnetOnly broadcast {
        (, address me,) = vm.readCallers();

        if (nft.phase() != Kumorai.Phase.Ended) {
            if (nft.numberMinted(me) < ALLOWLIST_MINTS) {
                // A tree with a single wallet: the root is its leaf and the proof is empty.
                nft.setAllowlistRoot(keccak256(bytes.concat(keccak256(abi.encode(me)))));
                nft.setPhase(Kumorai.Phase.Allowlist);
                uint256 count = ALLOWLIST_MINTS - nft.numberMinted(me);
                nft.allowlistMint{value: nft.allowlistPrice() * count}(count, new bytes32[](0));
                // Take the money out between the two phases, so the same test ETH pays for both.
                nft.withdraw();
            }
            if (nft.numberMinted(me) < TOTAL_MINTS) {
                nft.setPhase(Kumorai.Phase.Public);
                uint256 count = TOTAL_MINTS - nft.numberMinted(me);
                nft.publicMint{value: nft.publicPrice() * count}(count);
            }
        }
        if (address(nft).balance > 0) nft.withdraw();

        (uint256 subscriptionId,,) = drawer.vrfConfig();
        IVRFSubscriptionV2Plus vrf = IVRFSubscriptionV2Plus(address(drawer.coordinator()));
        vrf.addConsumer(subscriptionId, address(drawer));
        (, uint96 funded,,,) = vrf.getSubscription(subscriptionId);
        uint256 target = _vrfBalance();
        if (funded < target) vrf.fundSubscriptionWithNative{value: target - funded}(subscriptionId);

        if (nft.phase() != Kumorai.Phase.Ended) nft.endSale();
    }

    /// @notice Publish the metadata, then close the subscription and get the unused ETH back.
    function publishAndClose(string calldata baseURI) external testnetOnly broadcast {
        (, address me,) = vm.readCallers();
        nft.setBaseURI(baseURI);
        (uint256 subscriptionId,,) = drawer.vrfConfig();
        IVRFSubscriptionV2Plus(address(drawer.coordinator())).cancelSubscription(subscriptionId, me);
    }

    /// @dev Chainlink serves a request only if the balance covers its worst case, gas lane x 300k gas
    /// (100k callback + 200k verification) + premium. Whatever is not used comes back at the end.
    ///   Ethereum Sepolia: 500 gwei x 300k + 24% = 0.186 ETH
    ///   Arbitrum Sepolia:  50 gwei x 300k + 60% = 0.024 ETH, plus the cost of posting data to L1
    function _vrfBalance() private view returns (uint256) {
        return block.chainid == ARBITRUM_SEPOLIA ? 0.05 ether : 0.19 ether;
    }
}
