// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {VRFCoordinatorV2_5Mock} from "@chainlink/contracts/src/v0.8/vrf/mocks/VRFCoordinatorV2_5Mock.sol";

/// @notice Chainlink's mock with one ready-made, funded subscription, for local chains only.
/// @dev Normal subscription ids depend on the previous block hash, so the id a script sees while
/// simulating differs from the one it gets when broadcasting. A fixed id avoids that.
contract LocalVRFCoordinator is VRFCoordinatorV2_5Mock {
    uint256 public constant SUBSCRIPTION_ID = 1;

    constructor() VRFCoordinatorV2_5Mock(0.1 ether, 1 gwei, 0.004 ether) {
        s_subscriptionConfigs[SUBSCRIPTION_ID].owner = msg.sender;
        fundSubscription(SUBSCRIPTION_ID, 1_000 ether);
    }
}
