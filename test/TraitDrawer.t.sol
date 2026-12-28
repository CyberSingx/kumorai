// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {TraitDrawer} from "../src/TraitDrawer.sol";
import {Base} from "./Base.t.sol";

contract TraitDrawerTest is Base {
    function _addToFreshDrawer(uint256 optionCount, uint16[] memory weights) private returns (TraitDrawer fresh) {
        fresh = newDrawer();
        vm.prank(owner);
        fresh.addCategory("X", new string[](optionCount), weights);
    }

    // ------------------------------------------------------------------ table

    function test_TableMatchesConfigFile() public view {
        assertEq(drawer.categoryCount(), 7);
        string memory json = vm.readFile("config/traits.json");
        TraitDrawer.Category memory last = drawer.getCategory(6);
        assertEq(last.name, vm.parseJsonString(json, ".categories[6].name"));
        assertEq(last.options[9], vm.parseJsonString(json, ".categories[6].options[9].name"));
        assertEq(last.weights[9], vm.parseJsonUint(json, ".categories[6].options[9].weight"));
    }

    function test_LockedTableCannotChange() public {
        vm.startPrank(owner);
        vm.expectRevert(TraitDrawer.TableIsLocked.selector);
        drawer.addCategory("X", new string[](1), new uint16[](1));
        vm.expectRevert(TraitDrawer.TableIsLocked.selector);
        drawer.lockTable();
        vm.expectRevert(TraitDrawer.NFTAlreadySet.selector);
        drawer.setNFT(alice);
        vm.stopPrank();
    }

    function test_WeightsMustAddUp() public {
        uint16[] memory weights = new uint16[](2);
        (weights[0], weights[1]) = (5_000, 4_999);
        TraitDrawer fresh = newDrawer();
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(TraitDrawer.InvalidTotalWeight.selector, 9_999));
        fresh.addCategory("X", new string[](2), weights);
    }

    function test_OptionsAndWeightsMustMatch() public {
        TraitDrawer fresh = newDrawer();
        vm.startPrank(owner);
        vm.expectRevert(TraitDrawer.InvalidCategory.selector);
        fresh.addCategory("X", new string[](2), new uint16[](1));
        vm.expectRevert(TraitDrawer.InvalidCategory.selector);
        fresh.addCategory("X", new string[](0), new uint16[](0));
        vm.expectRevert(TraitDrawer.InvalidCategory.selector);
        fresh.addCategory("X", new string[](257), new uint16[](257));
        vm.stopPrank();
    }

    function test_CannotLockIncompleteTable() public {
        uint16[] memory weights = new uint16[](1);
        weights[0] = 10_000;
        TraitDrawer fresh = _addToFreshDrawer(1, weights);
        vm.prank(owner);
        vm.expectRevert(TraitDrawer.TableNotReady.selector);
        fresh.lockTable(); // NFT not linked

        fresh = newDrawer();
        vm.startPrank(owner);
        fresh.setNFT(address(nft));
        vm.expectRevert(TraitDrawer.TableNotReady.selector);
        fresh.lockTable(); // no categories
        vm.stopPrank();
    }

    // ------------------------------------------------------------- randomness

    function test_OnlyNFTCanRequest() public {
        vm.prank(owner);
        vm.expectRevert(TraitDrawer.OnlyNFT.selector);
        drawer.requestSeed();
    }

    function test_OwnerCannotSupplyTheSeed() public {
        uint256 requestId = requestReveal(1);
        vm.prank(owner);
        vm.expectRevert(TraitDrawer.OnlyCoordinator.selector);
        drawer.rawFulfillRandomWords(requestId, new uint256[](1));
    }

    function test_UnknownRequestIsRejected() public {
        requestReveal(1);
        vm.prank(address(coordinator));
        vm.expectRevert(TraitDrawer.UnknownRequest.selector);
        drawer.rawFulfillRandomWords(999, new uint256[](1));
    }

    function test_CannotRedrawAfterReveal() public {
        reveal(1);
        skip(30 days);
        vm.prank(owner);
        vm.expectRevert(TraitDrawer.AlreadyRevealed.selector);
        nft.requestReveal();
    }

    function test_RetryOnlyAfterTheRequestExpired() public {
        requestReveal(1);
        skip(25 hours - 1);
        vm.prank(owner);
        vm.expectRevert(TraitDrawer.RequestPending.selector);
        nft.requestReveal();

        skip(1);
        vm.prank(owner);
        uint256 second = nft.requestReveal();
        coordinator.fulfillRandomWords(second, address(drawer));
        assertTrue(drawer.revealed());
    }

    function test_FirstSeedIsFinal() public {
        uint256 first = requestReveal(1);
        skip(25 hours);
        vm.prank(owner);
        uint256 second = nft.requestReveal();

        uint256[] memory words = new uint256[](1);
        words[0] = 111;
        coordinator.fulfillRandomWordsWithOverride(first, address(drawer), words);
        words[0] = 222;
        coordinator.fulfillRandomWordsWithOverride(second, address(drawer), words);
        assertEq(drawer.seed(), 111);
    }

    /// @dev If the callback ran out of gas the seed would be lost, so check it fits with room to spare.
    function test_CallbackFitsGasLimit() public {
        uint256 requestId = requestReveal(1);
        vm.cool(address(drawer));
        uint256[] memory words = new uint256[](1);
        words[0] = type(uint256).max;
        vm.prank(address(coordinator));
        uint256 before = gasleft();
        drawer.rawFulfillRandomWords(requestId, words);
        assertLt(before - gasleft(), 75_000);
    }

    // ------------------------------------------------------------------- draw

    function test_DrawRevertsBeforeReveal() public {
        requestReveal(1);
        vm.expectRevert(TraitDrawer.NotRevealed.selector);
        drawer.draw(1);
    }

    function testFuzz_DrawIsStableAndInRange(uint256 seed, uint256 tokenId) public {
        uint256 requestId = requestReveal(1);
        uint256[] memory words = new uint256[](1);
        words[0] = seed;
        coordinator.fulfillRandomWordsWithOverride(requestId, address(drawer), words);

        uint8[] memory drawn = drawer.draw(tokenId);
        assertEq(abi.encode(drawn), abi.encode(drawer.draw(tokenId)));
        for (uint256 i; i < drawn.length; ++i) {
            assertLt(drawn[i], drawer.getCategory(i).options.length);
        }
    }

    function test_DrawRangeMatchesDraw() public {
        reveal(5);
        uint8[][] memory range = drawer.drawRange(2, 3);
        for (uint256 i; i < 3; ++i) {
            assertEq(abi.encode(range[i]), abi.encode(drawer.draw(2 + i)));
        }
    }

    /// @dev Over 10,000 tokens every option's share must match its weight within five standard deviations.
    function test_DistributionFollowsWeights() public {
        reveal(1);
        uint256 n = 10_000;
        uint256[10][7] memory counts;
        for (uint256 start = 1; start <= n; start += 1_000) {
            uint8[][] memory drawn = drawer.drawRange(start, 1_000);
            for (uint256 t; t < drawn.length; ++t) {
                for (uint256 c; c < 7; ++c) {
                    ++counts[c][drawn[t][c]];
                }
            }
        }
        for (uint256 c; c < 7; ++c) {
            uint16[] memory weights = drawer.getCategory(c).weights;
            for (uint256 o; o < weights.length; ++o) {
                // n equals TOTAL_WEIGHT, so the expected count is the weight and the variance is w(1 - w/n).
                uint256 w = weights[o];
                uint256 deviation = Math.sqrt(w * (n - w) / n) + 1;
                assertApproxEqAbs(counts[c][o], w, 5 * deviation);
            }
        }
    }

    function test_AdminFunctionsAreOwnerOnly() public {
        vm.startPrank(alice);
        bytes memory expected = abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice);
        vm.expectRevert(expected);
        drawer.setNFT(alice);
        vm.expectRevert(expected);
        drawer.lockTable();
        vm.expectRevert(expected);
        drawer.addCategory("X", new string[](1), new uint16[](1));
        vm.expectRevert(expected);
        drawer.setVRFConfig(TraitDrawer.VRFConfig(1, 0, false));
        vm.stopPrank();
    }
}
