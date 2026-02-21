// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IGovernance} from "../interfaces/IGovernance.sol";
import {ITreasury} from "../interfaces/ITreasury.sol";

abstract contract Treasury is ITreasury {
    uint16 internal constant BPS_DENOMINATOR = 10_000;

    struct TreasuryAllocation {
        uint16 capBps;
        uint16 approvalThresholdBps;
        uint16 quorumThresholdBps;
        uint256 timelockDuration;
        uint256 spent;
        uint256 reserved;
    }

    uint256 public totalDeposited;
    mapping(IGovernance.ProposalType => TreasuryAllocation) internal _allocations;

    function _initializeAllocations() internal {
        _allocations[IGovernance.ProposalType.HighConviction] = TreasuryAllocation({
            capBps: 6000,
            approvalThresholdBps: 6000,
            quorumThresholdBps: 4000,
            timelockDuration: 7 days,
            spent: 0,
            reserved: 0
        });

        _allocations[IGovernance.ProposalType.Experimental] = TreasuryAllocation({
            capBps: 3000,
            approvalThresholdBps: 5000,
            quorumThresholdBps: 2500,
            timelockDuration: 3 days,
            spent: 0,
            reserved: 0
        });

        _allocations[IGovernance.ProposalType.Operational] = TreasuryAllocation({
            capBps: 1000,
            approvalThresholdBps: 5000,
            quorumThresholdBps: 1500,
            timelockDuration: 1 days,
            spent: 0,
            reserved: 0
        });
    }

    function _increaseTotalDeposited(uint256 amount) internal {
        totalDeposited += amount;
    }

    function _reserveFunds(IGovernance.ProposalType proposalType, uint256 amount) internal {
        TreasuryAllocation storage allocation = _allocations[proposalType];
        uint256 available = _getAvailableCategoryFunds(proposalType);
        require(amount <= available, "Treasury: insufficient category funds");
        allocation.reserved += amount;
    }

    function _releaseReservedFunds(IGovernance.ProposalType proposalType, uint256 amount) internal {
        TreasuryAllocation storage allocation = _allocations[proposalType];
        if (amount > allocation.reserved) {
            allocation.reserved = 0;
            return;
        }

        allocation.reserved -= amount;
    }

    function _spendFunds(IGovernance.ProposalType proposalType, uint256 amount) internal {
        TreasuryAllocation storage allocation = _allocations[proposalType];
        require(amount <= allocation.reserved, "Treasury: amount not reserved");
        allocation.reserved -= amount;
        allocation.spent += amount;
    }

    function _allocationCap(
        IGovernance.ProposalType proposalType
    ) internal view returns (uint256) {
        TreasuryAllocation storage allocation = _allocations[proposalType];
        return (totalDeposited * allocation.capBps) / BPS_DENOMINATOR;
    }

    function _getAvailableCategoryFunds(
        IGovernance.ProposalType proposalType
    ) internal view returns (uint256) {
        TreasuryAllocation storage allocation = _allocations[proposalType];
        uint256 cap = _allocationCap(proposalType);
        if (cap <= allocation.spent + allocation.reserved) {
            return 0;
        }

        return cap - allocation.spent - allocation.reserved;
    }

    function _getAllocation(
        IGovernance.ProposalType proposalType
    ) internal view returns (TreasuryAllocation storage) {
        return _allocations[proposalType];
    }

    function getTreasuryAllocation(
        IGovernance.ProposalType proposalType
    ) external view override returns (TreasuryAllocationView memory) {
        TreasuryAllocation storage allocation = _allocations[proposalType];

        return
            TreasuryAllocationView({
                cap: _allocationCap(proposalType),
                spent: allocation.spent,
                reserved: allocation.reserved,
                approvalThresholdBps: allocation.approvalThresholdBps,
                quorumThresholdBps: allocation.quorumThresholdBps,
                timelockDuration: allocation.timelockDuration
            });
    }

    function getAvailableCategoryFunds(
        IGovernance.ProposalType proposalType
    ) external view override returns (uint256) {
        return _getAvailableCategoryFunds(proposalType);
    }
}