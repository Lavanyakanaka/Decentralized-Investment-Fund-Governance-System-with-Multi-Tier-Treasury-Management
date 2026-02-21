// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IGovernance} from "./IGovernance.sol";

interface ITreasury {
    struct TreasuryAllocationView {
        uint256 cap;
        uint256 spent;
        uint256 reserved;
        uint16 approvalThresholdBps;
        uint16 quorumThresholdBps;
        uint256 timelockDuration;
    }

    function getTreasuryAllocation(
        IGovernance.ProposalType proposalType
    ) external view returns (TreasuryAllocationView memory);

    function getAvailableCategoryFunds(
        IGovernance.ProposalType proposalType
    ) external view returns (uint256);
}