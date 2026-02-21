// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

library VotingPowerCalculator {
    uint256 internal constant POWER_SCALE = 1e9;

    function calculate(uint256 stakeAmountWei) internal pure returns (uint256) {
        if (stakeAmountWei == 0) {
            return 0;
        }

        return Math.sqrt(stakeAmountWei) / POWER_SCALE;
    }
}