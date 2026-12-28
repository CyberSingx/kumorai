// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {Kumorai} from "../src/Kumorai.sol";
import {Base} from "./Base.t.sol";

/// @dev Random buyers, phases and withdrawals in any order.
contract SaleHandler is Test {
    Kumorai private immutable nft;
    address private immutable owner;
    address[] public buyers;
    uint256 public paid;
    uint256 public withdrawn;
    uint256 public supplyAtEnd;
    bool public ended;
    uint256 private _endCalls;

    constructor(Kumorai nft_, address owner_) {
        (nft, owner) = (nft_, owner_);
        for (uint160 i = 1; i <= 6; ++i) {
            buyers.push(address(0xB000 + i));
        }
    }

    function buy(uint256 who, uint256 quantity) external {
        address buyer = buyers[who % buyers.length];
        quantity = bound(quantity, 1, 6);
        uint256 cost = nft.publicPrice() * quantity;
        vm.deal(buyer, cost);
        vm.prank(buyer);
        nft.publicMint{value: cost}(quantity);
        paid += cost;
    }

    /// @dev Pauses now and then, reopens most of the time.
    function setPhase(uint256 dice) external {
        vm.prank(owner);
        nft.setPhase(dice % 5 == 0 ? Kumorai.Phase.Closed : Kumorai.Phase.Public);
    }

    /// @dev Only late in a run, so that every run exercises the sale first.
    function endSale() external {
        if (++_endCalls < 12) return;
        vm.prank(owner);
        nft.endSale();
        ended = true;
        supplyAtEnd = nft.totalSupply();
    }

    function withdraw() external {
        withdrawn += address(nft).balance;
        vm.prank(owner);
        nft.withdraw();
    }

    function buyerCount() external view returns (uint256) {
        return buyers.length;
    }
}

contract InvariantsTest is Base {
    SaleHandler private handler;

    function setUp() public override {
        super.setUp();
        openPublic();
        handler = new SaleHandler(nft, owner);
        targetContract(address(handler));
    }

    function invariant_SupplyAndWalletLimits() public view {
        assertLe(nft.totalSupply(), MAX_SUPPLY);
        for (uint256 i; i < handler.buyerCount(); ++i) {
            assertLe(nft.numberMinted(handler.buyers(i)), MAX_PER_WALLET);
        }
    }

    function invariant_MoneyAddsUp() public view {
        assertEq(address(nft).balance + handler.withdrawn(), handler.paid());
        assertEq(handler.paid(), nft.totalSupply() * PUBLIC_PRICE);
    }

    function invariant_SupplyIsFixedOnceEnded() public view {
        if (handler.ended()) assertEq(nft.totalSupply(), handler.supplyAtEnd());
    }
}
