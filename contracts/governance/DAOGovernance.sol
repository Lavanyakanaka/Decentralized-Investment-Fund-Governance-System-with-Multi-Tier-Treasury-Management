// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IGovernance} from "../interfaces/IGovernance.sol";
import {Treasury} from "../treasury/Treasury.sol";
import {VotingPowerCalculator} from "./VotingPowerCalculator.sol";

contract DAOGovernance is IGovernance, Treasury, AccessControl, Pausable, ReentrancyGuard {
    bytes32 public constant PROPOSER_ROLE = keccak256("PROPOSER_ROLE");
    bytes32 public constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");
    bytes32 public constant GUARDIAN_ROLE = keccak256("GUARDIAN_ROLE");
    bytes32 public constant VOTER_ROLE = keccak256("VOTER_ROLE");

    uint256 public immutable votingDelay;
    uint256 public immutable votingPeriod;
    uint256 public immutable minProposerPower;
    uint256 public immutable gracePeriod;

    uint256 public proposalCount;
    uint256 public totalBaseVotingPower;

    struct Proposal {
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
        bool fundsReserved;
    }

    struct Member {
        uint256 stakeAmount;
        address delegate;
    }

    mapping(uint256 proposalId => Proposal) private _proposals;
    mapping(uint256 proposalId => mapping(address voter => Receipt)) private _receipts;
    mapping(address => Member) public members;
    mapping(address => uint256) public delegatedVotingPower;

    event ProposalCreated(
        uint256 indexed proposalId,
        address indexed proposer,
        ProposalType indexed proposalType,
        uint256 amount,
        address recipient,
        uint256 startTime,
        uint256 endTime,
        string description
    );
    event VoteCast(
        uint256 indexed proposalId,
        address indexed voter,
        uint8 support,
        uint256 weight,
        string reason
    );
    event DelegationChanged(
        address indexed delegator,
        address indexed fromDelegate,
        address indexed toDelegate
    );
    event ProposalQueued(uint256 indexed proposalId, uint256 eta);
    event ProposalExecuted(uint256 indexed proposalId, address indexed executor, uint256 amount);
    event ProposalCanceled(uint256 indexed proposalId, address indexed guardian);
    event FundsTransferred(
        uint256 indexed proposalId,
        ProposalType indexed proposalType,
        address indexed recipient,
        uint256 amount
    );
    event MemberDeposited(address indexed member, uint256 amount, uint256 newStake);
    event EmergencyPause(address indexed guardian);
    event EmergencyUnpause(address indexed guardian);

    error InvalidRecipient();
    error InvalidAmount();
    error InvalidVoteType();
    error ProposalNotFound();
    error AlreadyVoted();
    error VotingClosed();
    error VotingNotStarted();
    error ProposalNotSuccessful();
    error NotQueued();
    error TimelockNotExpired();
    error TimelockExpired();
    error ProposalAlreadyFinalized();
    error InsufficientProposerPower();
    error DelegateLoop();
    error CannotDelegateToSelf();
    error MustUndelegateToVote();
    error NoVotingPower();

    constructor(
        uint256 votingDelaySeconds,
        uint256 votingPeriodSeconds,
        uint256 minProposerPowerValue,
        uint256 gracePeriodSeconds,
        address admin,
        address guardian,
        address executor
    ) {
        require(admin != address(0), "admin=0");
        require(guardian != address(0), "guardian=0");
        require(executor != address(0), "executor=0");
        require(votingPeriodSeconds > 0, "votingPeriod=0");

        votingDelay = votingDelaySeconds;
        votingPeriod = votingPeriodSeconds;
        minProposerPower = minProposerPowerValue;
        gracePeriod = gracePeriodSeconds;

        _initializeAllocations();

        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(GUARDIAN_ROLE, guardian);
        _grantRole(EXECUTOR_ROLE, executor);
    }

    receive() external payable {
        deposit();
    }

    /// @notice Deposits ETH into DAO treasury and updates voting power.
    function deposit() public payable override whenNotPaused {
        if (msg.value == 0) revert InvalidAmount();

        Member storage member = members[msg.sender];
        uint256 oldBasePower = _baseVotingPower(msg.sender);

        member.stakeAmount += msg.value;
        _increaseTotalDeposited(msg.value);

        uint256 newBasePower = _baseVotingPower(msg.sender);
        _syncDelegatedPowerOnStakeChange(msg.sender, oldBasePower, newBasePower);

        totalBaseVotingPower = totalBaseVotingPower - oldBasePower + newBasePower;

        if (!hasRole(VOTER_ROLE, msg.sender)) {
            _grantRole(VOTER_ROLE, msg.sender);
        }
        if (newBasePower >= minProposerPower && !hasRole(PROPOSER_ROLE, msg.sender)) {
            _grantRole(PROPOSER_ROLE, msg.sender);
        }

        emit MemberDeposited(msg.sender, msg.value, member.stakeAmount);
    }

    /// @notice Creates a new treasury proposal.
    function propose(
        ProposalType proposalType,
        address recipient,
        uint256 amount,
        string calldata description
    ) external override whenNotPaused returns (uint256) {
        if (!hasRole(PROPOSER_ROLE, msg.sender) || getVotingPower(msg.sender) < minProposerPower) {
            revert InsufficientProposerPower();
        }
        if (recipient == address(0)) revert InvalidRecipient();
        if (amount == 0) revert InvalidAmount();
        require(amount <= _getAvailableCategoryFunds(proposalType), "insufficient category liquidity");

        proposalCount += 1;
        uint256 proposalId = proposalCount;

        Proposal storage proposal = _proposals[proposalId];
        proposal.id = proposalId;
        proposal.proposer = msg.sender;
        proposal.proposalType = proposalType;
        proposal.recipient = recipient;
        proposal.amount = amount;
        proposal.description = description;
        proposal.startTime = block.timestamp + votingDelay;
        proposal.endTime = proposal.startTime + votingPeriod;

        emit ProposalCreated(
            proposalId,
            msg.sender,
            proposalType,
            amount,
            recipient,
            proposal.startTime,
            proposal.endTime,
            description
        );

        return proposalId;
    }

    /// @notice Casts a vote on an active proposal.
    function castVote(uint256 proposalId, VoteType support) external override whenNotPaused {
        if (uint8(support) > uint8(VoteType.Abstain)) revert InvalidVoteType();
        Proposal storage proposal = _proposalOrRevert(proposalId);

        ProposalState state = _state(proposal);
        if (state == ProposalState.Pending) revert VotingNotStarted();
        if (state != ProposalState.Active) revert VotingClosed();

        Receipt storage receipt = _receipts[proposalId][msg.sender];
        if (receipt.hasVoted) revert AlreadyVoted();

        if (members[msg.sender].delegate != address(0)) revert MustUndelegateToVote();

        uint256 votingPower = getVotingPower(msg.sender);
        if (votingPower == 0) revert NoVotingPower();

        receipt.hasVoted = true;
        receipt.support = support;
        receipt.votes = votingPower;

        if (support == VoteType.For) {
            proposal.forVotes += votingPower;
        } else if (support == VoteType.Against) {
            proposal.againstVotes += votingPower;
        } else {
            proposal.abstainVotes += votingPower;
        }

        emit VoteCast(proposalId, msg.sender, uint8(support), votingPower, "");
    }

    /// @notice Delegates voting power to another member.
    function delegate(address delegatee) external override whenNotPaused {
        if (delegatee == address(0)) revert InvalidRecipient();
        if (delegatee == msg.sender) revert CannotDelegateToSelf();
        if (_createsDelegationLoop(msg.sender, delegatee)) revert DelegateLoop();

        Member storage member = members[msg.sender];
        address currentDelegate = member.delegate;
        uint256 basePower = _baseVotingPower(msg.sender);

        if (currentDelegate == delegatee) {
            return;
        }

        if (currentDelegate != address(0)) {
            delegatedVotingPower[currentDelegate] -= basePower;
        }

        member.delegate = delegatee;
        delegatedVotingPower[delegatee] += basePower;

        emit DelegationChanged(msg.sender, currentDelegate, delegatee);
    }

    /// @notice Revokes delegation and restores self voting.
    function undelegate() external override whenNotPaused {
        Member storage member = members[msg.sender];
        address currentDelegate = member.delegate;
        require(currentDelegate != address(0), "not delegated");

        uint256 basePower = _baseVotingPower(msg.sender);
        delegatedVotingPower[currentDelegate] -= basePower;

        member.delegate = address(0);
        emit DelegationChanged(msg.sender, currentDelegate, address(0));
    }

    /// @notice Queues a successful proposal in timelock.
    function queue(uint256 proposalId) external override whenNotPaused {
        Proposal storage proposal = _proposalOrRevert(proposalId);
        ProposalState state = _state(proposal);
        if (state != ProposalState.Succeeded) revert ProposalNotSuccessful();

        _reserveFunds(proposal.proposalType, proposal.amount);
        proposal.fundsReserved = true;

        uint256 timelockDuration = _getAllocation(proposal.proposalType).timelockDuration;
        proposal.eta = block.timestamp + timelockDuration;

        emit ProposalQueued(proposalId, proposal.eta);
    }

    /// @notice Executes a queued proposal after timelock.
    function execute(
        uint256 proposalId
    ) external override whenNotPaused nonReentrant onlyRole(EXECUTOR_ROLE) {
        Proposal storage proposal = _proposalOrRevert(proposalId);
        if (_state(proposal) != ProposalState.Queued) revert NotQueued();
        if (block.timestamp < proposal.eta) revert TimelockNotExpired();
        if (block.timestamp > proposal.eta + gracePeriod) revert TimelockExpired();
        if (proposal.executed || proposal.canceled) revert ProposalAlreadyFinalized();

        proposal.executed = true;
        _spendFunds(proposal.proposalType, proposal.amount);

        require(address(this).balance >= proposal.amount, "insufficient treasury balance");

        (bool success, ) = proposal.recipient.call{value: proposal.amount}("");
        require(success, "transfer failed");

        emit FundsTransferred(proposalId, proposal.proposalType, proposal.recipient, proposal.amount);
        emit ProposalExecuted(proposalId, msg.sender, proposal.amount);
    }

    /// @notice Guardian cancellation for queued/suspicious proposals.
    function cancel(uint256 proposalId) external override onlyRole(GUARDIAN_ROLE) {
        Proposal storage proposal = _proposalOrRevert(proposalId);
        ProposalState state = _state(proposal);
        require(
            state == ProposalState.Queued ||
                state == ProposalState.Active ||
                state == ProposalState.Pending ||
                state == ProposalState.Succeeded,
            "cannot cancel terminal"
        );
        if (proposal.canceled || proposal.executed) revert ProposalAlreadyFinalized();

        proposal.canceled = true;
        if (proposal.fundsReserved) {
            _releaseReservedFunds(proposal.proposalType, proposal.amount);
            proposal.fundsReserved = false;
        }

        emit ProposalCanceled(proposalId, msg.sender);
    }

    /// @notice Releases reservation for expired queued proposal.
    function releaseExpiredReservation(uint256 proposalId) external {
        Proposal storage proposal = _proposalOrRevert(proposalId);
        require(_state(proposal) == ProposalState.Expired, "not expired");
        require(proposal.fundsReserved, "no reservation");
        proposal.fundsReserved = false;
        _releaseReservedFunds(proposal.proposalType, proposal.amount);
    }

    function pause() external onlyRole(GUARDIAN_ROLE) {
        _pause();
        emit EmergencyPause(msg.sender);
    }

    function unpause() external onlyRole(GUARDIAN_ROLE) {
        _unpause();
        emit EmergencyUnpause(msg.sender);
    }

    /// @notice Returns member voting power (self power + delegated power), 0 if delegated away.
    function getVotingPower(address member) public view override returns (uint256) {
        if (members[member].delegate != address(0)) {
            return 0;
        }
        return _baseVotingPower(member) + delegatedVotingPower[member];
    }

    function getProposalState(uint256 proposalId) external view override returns (ProposalState) {
        return _state(_proposalOrRevert(proposalId));
    }

    function getProposal(uint256 proposalId) external view returns (ProposalView memory) {
        Proposal storage proposal = _proposalOrRevert(proposalId);
        return
            ProposalView({
                id: proposal.id,
                proposer: proposal.proposer,
                proposalType: proposal.proposalType,
                recipient: proposal.recipient,
                amount: proposal.amount,
                description: proposal.description,
                startTime: proposal.startTime,
                endTime: proposal.endTime,
                forVotes: proposal.forVotes,
                againstVotes: proposal.againstVotes,
                abstainVotes: proposal.abstainVotes,
                eta: proposal.eta,
                canceled: proposal.canceled,
                executed: proposal.executed
            });
    }

    function getReceipt(uint256 proposalId, address voter) external view returns (Receipt memory) {
        return _receipts[proposalId][voter];
    }

    function hasVoted(uint256 proposalId, address voter) external view returns (bool) {
        return _receipts[proposalId][voter].hasVoted;
    }

    function quorumReached(uint256 proposalId) public view returns (bool) {
        Proposal storage proposal = _proposalOrRevert(proposalId);
        TreasuryAllocation storage allocation = _getAllocation(proposal.proposalType);

        uint256 totalParticipation = proposal.forVotes + proposal.againstVotes + proposal.abstainVotes;
        if (totalBaseVotingPower == 0) {
            return false;
        }
        return totalParticipation * BPS_DENOMINATOR >= totalBaseVotingPower * allocation.quorumThresholdBps;
    }

    function approvalReached(uint256 proposalId) public view returns (bool) {
        Proposal storage proposal = _proposalOrRevert(proposalId);
        TreasuryAllocation storage allocation = _getAllocation(proposal.proposalType);

        uint256 decisiveVotes = proposal.forVotes + proposal.againstVotes;
        if (decisiveVotes == 0) {
            return false;
        }

        return proposal.forVotes * BPS_DENOMINATOR >= decisiveVotes * allocation.approvalThresholdBps;
    }

    function proposalEta(uint256 proposalId) external view returns (uint256) {
        return _proposalOrRevert(proposalId).eta;
    }

    function _state(Proposal storage proposal) internal view returns (ProposalState) {
        if (proposal.id == 0) {
            revert ProposalNotFound();
        }
        if (proposal.canceled) {
            return ProposalState.Canceled;
        }
        if (proposal.executed) {
            return ProposalState.Executed;
        }
        if (block.timestamp < proposal.startTime) {
            return ProposalState.Pending;
        }
        if (block.timestamp <= proposal.endTime) {
            return ProposalState.Active;
        }

        bool didQuorum = quorumReached(proposal.id);
        bool didApproval = approvalReached(proposal.id);

        if (!didQuorum || !didApproval) {
            return ProposalState.Defeated;
        }

        if (proposal.eta == 0) {
            return ProposalState.Succeeded;
        }

        if (block.timestamp > proposal.eta + gracePeriod) {
            return ProposalState.Expired;
        }

        return ProposalState.Queued;
    }

    function _proposalOrRevert(uint256 proposalId) internal view returns (Proposal storage) {
        Proposal storage proposal = _proposals[proposalId];
        if (proposal.id == 0) revert ProposalNotFound();
        return proposal;
    }

    function _baseVotingPower(address member) internal view returns (uint256) {
        return VotingPowerCalculator.calculate(members[member].stakeAmount);
    }

    function _createsDelegationLoop(address delegator, address delegatee) internal view returns (bool) {
        address cursor = delegatee;
        while (cursor != address(0)) {
            if (cursor == delegator) {
                return true;
            }
            cursor = members[cursor].delegate;
        }
        return false;
    }

    function _syncDelegatedPowerOnStakeChange(
        address member,
        uint256 oldBasePower,
        uint256 newBasePower
    ) internal {
        address delegatee = members[member].delegate;
        if (delegatee != address(0)) {
            if (newBasePower >= oldBasePower) {
                delegatedVotingPower[delegatee] += (newBasePower - oldBasePower);
            } else {
                delegatedVotingPower[delegatee] -= (oldBasePower - newBasePower);
            }
        }
    }
}