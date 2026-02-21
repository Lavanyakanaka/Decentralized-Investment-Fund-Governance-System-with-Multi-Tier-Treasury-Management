// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IGovernance {
    enum ProposalType {
        HighConviction,
        Experimental,
        Operational
    }

    enum ProposalState {
        Pending,
        Active,
        Succeeded,
        Defeated,
        Queued,
        Executed,
        Canceled,
        Expired
    }

    enum VoteType {
        Against,
        For,
        Abstain
    }

    struct ProposalView {
        uint256 id;
        address proposer;
        ProposalType proposalType;
        address recipient;
        uint256 amount;
        string description;
        uint256 startTime;
        uint256 endTime;
        uint256 forVotes;
        uint256 againstVotes;
        uint256 abstainVotes;
        uint256 eta;
        bool canceled;
        bool executed;
    }

    struct Receipt {
        bool hasVoted;
        VoteType support;
        uint256 votes;
    }

    function deposit() external payable;

    function propose(
        ProposalType proposalType,
        address recipient,
        uint256 amount,
        string calldata description
    ) external returns (uint256);

    function castVote(uint256 proposalId, VoteType support) external;

    function delegate(address delegatee) external;

    function undelegate() external;

    function queue(uint256 proposalId) external;

    function execute(uint256 proposalId) external;

    function cancel(uint256 proposalId) external;

    function getProposalState(uint256 proposalId) external view returns (ProposalState);

    function getVotingPower(address member) external view returns (uint256);
}