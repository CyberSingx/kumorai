// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC721A} from "erc721a/contracts/IERC721A.sol";
import {Kumorai} from "../src/Kumorai.sol";
import {TraitDrawer} from "../src/TraitDrawer.sol";
import {Base} from "./Base.t.sol";

contract KumoraiTest is Base {
    event BatchMetadataUpdate(uint256 _fromTokenId, uint256 _toTokenId);

    // -------------------------------------------------------------- allowlist

    function _leaf(address account) private pure returns (bytes32) {
        return keccak256(bytes.concat(keccak256(abi.encode(account))));
    }

    /// @dev Two-leaf tree holding alice and bob.
    function _openAllowlist() private returns (bytes32[] memory aliceProof) {
        (bytes32 a, bytes32 b) = (_leaf(alice), _leaf(bob));
        bytes32 root = a < b ? keccak256(abi.encode(a, b)) : keccak256(abi.encode(b, a));
        vm.startPrank(owner);
        nft.setAllowlistRoot(root);
        nft.setPhase(Kumorai.Phase.Allowlist);
        vm.stopPrank();
        aliceProof = new bytes32[](1);
        aliceProof[0] = b;
    }

    function test_AllowlistMint() public {
        bytes32[] memory proof = _openAllowlist();
        vm.prank(alice);
        nft.allowlistMint{value: ALLOWLIST_PRICE * 2}(2, proof);
        assertEq(nft.balanceOf(alice), 2);
        assertEq(nft.ownerOf(1), alice, "ids start at 1");
    }

    function test_AllowlistMint_RevertsWithSomeoneElsesProof() public {
        bytes32[] memory proof = _openAllowlist();
        address mallory = makeAddr("mallory");
        vm.deal(mallory, 1 ether);
        vm.prank(mallory);
        vm.expectRevert(Kumorai.NotAllowlisted.selector);
        nft.allowlistMint{value: ALLOWLIST_PRICE}(1, proof);
    }

    function test_AllowlistMint_RevertsWhenRootNotSet() public {
        vm.prank(owner);
        nft.setPhase(Kumorai.Phase.Allowlist);
        vm.prank(alice);
        vm.expectRevert(Kumorai.NotAllowlisted.selector);
        nft.allowlistMint{value: ALLOWLIST_PRICE}(1, new bytes32[](0));
    }

    function test_WalletLimitSpansBothPhases() public {
        bytes32[] memory proof = _openAllowlist();
        vm.prank(alice);
        nft.allowlistMint{value: ALLOWLIST_PRICE * 3}(3, proof);
        openPublic();
        vm.prank(alice);
        vm.expectRevert(Kumorai.WalletLimitExceeded.selector);
        nft.publicMint{value: PUBLIC_PRICE * 3}(3);
        buy(alice, 2);
        assertEq(nft.numberMinted(alice), 5);
    }

    function test_WalletLimitSurvivesTransfer() public {
        openPublic();
        buy(alice, 5);
        vm.startPrank(alice);
        nft.transferFrom(alice, bob, 1);
        vm.expectRevert(Kumorai.WalletLimitExceeded.selector);
        nft.publicMint{value: PUBLIC_PRICE}(1);
        vm.stopPrank();
    }

    // ------------------------------------------------------------ public sale

    function test_MintRevertsInWrongPhase() public {
        vm.startPrank(alice);
        vm.expectRevert(Kumorai.WrongPhase.selector);
        nft.publicMint{value: PUBLIC_PRICE}(1);
        vm.expectRevert(Kumorai.WrongPhase.selector);
        nft.allowlistMint{value: ALLOWLIST_PRICE}(1, new bytes32[](0));
        vm.stopPrank();
    }

    function testFuzz_PublicMintNeedsExactPayment(uint256 quantity, uint256 value) public {
        quantity = bound(quantity, 1, MAX_PER_WALLET);
        value = bound(value, 0, 10 ether);
        openPublic();
        uint256 expected = PUBLIC_PRICE * quantity;
        vm.prank(alice);
        if (value != expected) {
            vm.expectRevert(abi.encodeWithSelector(Kumorai.WrongPayment.selector, expected));
        }
        nft.publicMint{value: value}(quantity);
        assertEq(nft.balanceOf(alice), value == expected ? quantity : 0);
    }

    function testFuzz_HugeQuantityReverts(uint256 quantity) public {
        quantity = bound(quantity, MAX_SUPPLY + 1, type(uint256).max);
        openPublic();
        vm.prank(alice);
        vm.expectRevert(Kumorai.SoldOut.selector);
        nft.publicMint(quantity);
    }

    function test_CannotExceedSupply() public {
        openPublic();
        for (uint160 i = 1; i <= 4; ++i) {
            address buyer = address(0xB000 + i);
            vm.deal(buyer, 1 ether);
            buy(buyer, 5);
        }
        assertEq(nft.totalSupply(), MAX_SUPPLY);
        vm.prank(alice);
        vm.expectRevert(Kumorai.SoldOut.selector);
        nft.publicMint{value: PUBLIC_PRICE}(1);
    }

    // -------------------------------------------------------------- lifecycle

    function test_SaleCannotOpenBeforeTableIsLocked() public {
        vm.startPrank(owner);
        TraitDrawer unlocked = newDrawer();
        Kumorai other = newNFT(unlocked);
        vm.expectRevert(Kumorai.TraitTableNotLocked.selector);
        other.setPhase(Kumorai.Phase.Public);
        vm.stopPrank();
    }

    function test_EndedSaleCannotReopen() public {
        openPublic();
        buy(alice, 1);
        vm.startPrank(owner);
        nft.endSale();
        vm.expectRevert(Kumorai.SaleHasEnded.selector);
        nft.setPhase(Kumorai.Phase.Public);
        vm.expectRevert(Kumorai.SaleHasEnded.selector);
        nft.setAllowlistRoot(bytes32(uint256(1)));
        vm.stopPrank();

        vm.prank(alice);
        vm.expectRevert(Kumorai.WrongPhase.selector);
        nft.publicMint{value: PUBLIC_PRICE}(1);
    }

    function test_EndSaleOnlyThroughEndSale() public {
        vm.prank(owner);
        vm.expectRevert(Kumorai.WrongPhase.selector);
        nft.setPhase(Kumorai.Phase.Ended);
    }

    function test_EndSaleNeedsAtLeastOneToken() public {
        vm.prank(owner);
        vm.expectRevert(Kumorai.NothingMinted.selector);
        nft.endSale();
    }

    function test_CannotRequestRevealDuringSale() public {
        openPublic();
        buy(alice, 1);
        vm.prank(owner);
        vm.expectRevert(Kumorai.WrongPhase.selector);
        nft.requestReveal();
    }

    function test_FullRevealFlow() public {
        openPublic();
        buy(alice, 3);
        assertEq(nft.tokenURI(1), BOX_URI);

        vm.startPrank(owner);
        nft.endSale();
        uint256 requestId = nft.requestReveal();
        vm.expectRevert(Kumorai.NotRevealed.selector);
        nft.setBaseURI("ipfs://early/");
        vm.stopPrank();

        coordinator.fulfillRandomWords(requestId, address(drawer));
        assertEq(nft.tokenURI(1), BOX_URI, "box stays until images are published");
        (string[] memory categories, string[] memory options) = nft.traitsOf(1);
        assertEq(categories.length, 7);
        assertEq(options.length, 7);
        assertEq(categories[0], "Background");

        vm.startPrank(owner);
        vm.expectEmit(address(nft));
        emit BatchMetadataUpdate(1, 3);
        nft.setBaseURI("ipfs://final/");
        assertEq(nft.tokenURI(3), "ipfs://final/3.json");
        nft.freezeMetadata();
        vm.expectRevert(Kumorai.MetadataIsFrozen.selector);
        nft.setBaseURI("ipfs://other/");
        vm.stopPrank();
    }

    function test_FreezeNeedsPublishedMetadata() public {
        reveal(1);
        vm.startPrank(owner);
        vm.expectRevert(Kumorai.EmptyBaseURI.selector);
        nft.freezeMetadata();
        vm.expectRevert(Kumorai.EmptyBaseURI.selector);
        nft.setBaseURI("");
        vm.stopPrank();
    }

    function test_UnmintedTokenHasNoTraitsOrURI() public {
        reveal(2);
        vm.expectRevert(IERC721A.OwnerQueryForNonexistentToken.selector);
        nft.traitsOf(3);
        vm.expectRevert(IERC721A.URIQueryForNonexistentToken.selector);
        nft.tokenURI(3);
    }

    // ------------------------------------------------------- money and access

    function test_Withdraw() public {
        openPublic();
        buy(alice, 4);
        vm.prank(owner);
        nft.withdraw();
        assertEq(owner.balance, PUBLIC_PRICE * 4);
        assertEq(address(nft).balance, 0);
    }

    function test_Royalty() public view {
        (address receiver, uint256 amount) = nft.royaltyInfo(1, 1 ether);
        assertEq(receiver, royaltyReceiver);
        assertEq(amount, 0.05 ether);
    }

    function test_SupportsInterfaces() public view {
        assertTrue(nft.supportsInterface(0x80ac58cd), "ERC-721");
        assertTrue(nft.supportsInterface(0x5b5e139f), "ERC-721 metadata");
        assertTrue(nft.supportsInterface(0x2a55205a), "ERC-2981");
        assertTrue(nft.supportsInterface(0x49064906), "ERC-4906");
        assertTrue(nft.supportsInterface(0x01ffc9a7), "ERC-165");
        assertFalse(nft.supportsInterface(0xffffffff));
    }

    function test_AdminFunctionsAreOwnerOnly() public {
        bytes[] memory calls = new bytes[](8);
        calls[0] = abi.encodeCall(nft.setPhase, (Kumorai.Phase.Public));
        calls[1] = abi.encodeCall(nft.setAllowlistRoot, (bytes32(0)));
        calls[2] = abi.encodeCall(nft.endSale, ());
        calls[3] = abi.encodeCall(nft.requestReveal, ());
        calls[4] = abi.encodeCall(nft.setBaseURI, ("x"));
        calls[5] = abi.encodeCall(nft.freezeMetadata, ());
        calls[6] = abi.encodeCall(nft.setDefaultRoyalty, (alice, 1));
        calls[7] = abi.encodeCall(nft.withdraw, ());
        bytes memory expected = abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice);
        for (uint256 i; i < calls.length; ++i) {
            vm.prank(alice);
            (bool ok, bytes memory result) = address(nft).call(calls[i]);
            assertFalse(ok);
            assertEq(result, expected);
        }
    }
}
