// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {Deploy} from "../script/Deploy.s.sol";
import {Kumorai} from "../src/Kumorai.sol";
import {TraitDrawer} from "../src/TraitDrawer.sol";

contract DeployTest is Test {
    function test_LocalDeploymentIsReadyToOpen() public {
        (Kumorai nft, TraitDrawer drawer) = new Deploy().run();
        assertTrue(drawer.locked());
        assertEq(drawer.nft(), address(nft));
        assertEq(address(nft.drawer()), address(drawer));
        assertEq(drawer.owner(), nft.owner());
        assertEq(uint256(nft.phase()), uint256(Kumorai.Phase.Closed));
    }

    function test_UnknownChainIsRefused() public {
        Deploy deploy = new Deploy();
        vm.chainId(1);
        vm.expectRevert(abi.encodeWithSelector(Deploy.UnsupportedChain.selector, 1));
        deploy.run();
    }
}
