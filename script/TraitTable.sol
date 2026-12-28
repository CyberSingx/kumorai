// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Vm} from "forge-std/Vm.sol";
import {TraitDrawer} from "../src/TraitDrawer.sol";

/// @notice Loads config/traits.json, the same file the image scripts use, into a TraitDrawer.
library TraitTable {
    Vm private constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));

    function load(TraitDrawer drawer) internal {
        string memory json = vm.readFile("config/traits.json");
        for (uint256 i; vm.keyExistsJson(json, _item(".categories", i)); ++i) {
            string memory category = _item(".categories", i);
            string memory options = string.concat(category, ".options");
            uint256 count = 0;
            while (vm.keyExistsJson(json, _item(options, count))) ++count;

            string[] memory names = new string[](count);
            uint16[] memory weights = new uint16[](count);
            for (uint256 j; j < count; ++j) {
                names[j] = vm.parseJsonString(json, string.concat(_item(options, j), ".name"));
                uint256 weight = vm.parseJsonUint(json, string.concat(_item(options, j), ".weight"));
                require(weight <= type(uint16).max, "weight too large");
                // forge-lint: disable-next-line(unsafe-typecast)
                weights[j] = uint16(weight);
            }
            drawer.addCategory(vm.parseJsonString(json, string.concat(category, ".name")), names, weights);
        }
    }

    function _item(string memory array, uint256 index) private pure returns (string memory) {
        return string.concat(array, "[", vm.toString(index), "]");
    }
}
