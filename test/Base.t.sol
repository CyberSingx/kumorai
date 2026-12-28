// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {Kumorai} from "../src/Kumorai.sol";
import {TraitDrawer} from "../src/TraitDrawer.sol";
import {LocalVRFCoordinator} from "../script/LocalVRFCoordinator.sol";
import {TraitTable} from "../script/TraitTable.sol";

/// @dev Both contracts deployed with the real rarity table, table locked, sale closed.
abstract contract Base is Test {
    uint256 internal constant ALLOWLIST_PRICE = 0.04 ether;
    uint256 internal constant PUBLIC_PRICE = 0.05 ether;
    uint256 internal constant MAX_SUPPLY = 20;
    uint256 internal constant MAX_PER_WALLET = 5;
    string internal constant BOX_URI = "ipfs://box/box.json";

    address internal owner = makeAddr("owner");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal royaltyReceiver = makeAddr("royalty");

    LocalVRFCoordinator internal coordinator;
    TraitDrawer internal drawer;
    Kumorai internal nft;
    uint256 internal subscriptionId;

    function setUp() public virtual {
        vm.warp(1_800_000_000);
        vm.deal(alice, 100 ether);
        vm.deal(bob, 100 ether);

        coordinator = new LocalVRFCoordinator();
        subscriptionId = coordinator.SUBSCRIPTION_ID();

        vm.startPrank(owner);
        drawer = newDrawer();
        TraitTable.load(drawer);
        nft = newNFT(drawer);
        drawer.setNFT(address(nft));
        drawer.lockTable();
        vm.stopPrank();
        coordinator.addConsumer(subscriptionId, address(drawer));
    }

    function newDrawer() internal returns (TraitDrawer) {
        return
            new TraitDrawer(
                owner, address(coordinator), TraitDrawer.VRFConfig(subscriptionId, bytes32(uint256(1)), false)
            );
    }

    function newNFT(TraitDrawer drawer_) internal returns (Kumorai) {
        return new Kumorai(
            "Kumorai",
            "KUMO",
            owner,
            address(drawer_),
            Kumorai.SaleConfig(MAX_SUPPLY, MAX_PER_WALLET, ALLOWLIST_PRICE, PUBLIC_PRICE),
            royaltyReceiver,
            500,
            BOX_URI
        );
    }

    function openPublic() internal {
        vm.prank(owner);
        nft.setPhase(Kumorai.Phase.Public);
    }

    function buy(address buyer, uint256 quantity) internal {
        vm.prank(buyer);
        nft.publicMint{value: PUBLIC_PRICE * quantity}(quantity);
    }

    /// @dev Sell `quantity` tokens to alice, end the sale and request the seed.
    function requestReveal(uint256 quantity) internal returns (uint256 requestId) {
        openPublic();
        buy(alice, quantity);
        vm.startPrank(owner);
        nft.endSale();
        requestId = nft.requestReveal();
        vm.stopPrank();
    }

    function reveal(uint256 quantity) internal {
        coordinator.fulfillRandomWords(requestReveal(quantity), address(drawer));
    }
}
