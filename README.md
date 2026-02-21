# CryptoVentures DAO Governance System

Production-style decentralized investment governance backend for a multi-tier treasury DAO.

## Overview

This project implements an on-chain governance system for **CryptoVentures DAO** with:

- ETH stake-based membership and weighted voting power (square-root weighting)
- Proposal lifecycle: `Pending -> Active -> Succeeded/Defeated -> Queued -> Executed/Canceled/Expired`
- Delegation with loop protection and revocation
- Time-locked execution with guardian cancellation and pause controls
- Multi-tier treasury categories with independent quorum, approval, and timelock settings
- Role-based access control for proposer, voter, executor, and guardian responsibilities

## Architecture

### Contracts

- `contracts/governance/DAOGovernance.sol`
  - Main governance core (proposals, voting, delegation, timelock queue/execute, roles, emergency controls)
- `contracts/treasury/Treasury.sol`
  - Treasury category configuration, cap accounting, reserved/spent tracking
- `contracts/governance/VotingPowerCalculator.sol`
  - Weighted voting utility (`sqrt(stake)` scaling)
- `contracts/interfaces/IGovernance.sol`
- `contracts/interfaces/ITreasury.sol`

### Treasury Tiers

Configured in basis points (BPS):

- **HighConviction**: 60% cap, 60% approval, 40% quorum, 7-day timelock
- **Experimental**: 30% cap, 50% approval, 25% quorum, 3-day timelock
- **Operational**: 10% cap, 50% approval, 15% quorum, 1-day timelock

## State Machine

- `Pending`: voting delay not elapsed
- `Active`: voting open
- `Succeeded`: approved and quorum met
- `Defeated`: rejected / tie / insufficient participation
- `Queued`: approved and waiting for timelock
- `Executed`: transferred successfully
- `Canceled`: guardian canceled
- `Expired`: execution grace period exceeded

## Setup

### Prerequisites

- Node.js 20+
- npm 10+

### Install

```bash
npm install
```

### Environment

```bash
cp .env.example .env
```

Set:

- `RPC_URL`
- `DEPLOYER_PRIVATE_KEY`
- `REPORT_GAS` (optional)

## Usage

### Compile

```bash
npm run build
```

### Run tests

```bash
npm test
```

### Deploy (localhost)

```bash
npx hardhat node
npm run deploy:local
```

### Seed state (localhost)

```bash
npm run seed:local
```

## Key Design Decisions

- **Whale mitigation**: voting weight uses square-root stake instead of linear stake.
- **Delegation simplicity and security**: non-transitive delegation with loop prevention.
- **Execution safety**: queued proposals are delayed and can be canceled by guardians.
- **Gas-aware tallying**: running totals (`forVotes`, `againstVotes`, `abstainVotes`) are stored incrementally.
- **Treasury controls**: category-specific caps and reservation accounting prevent category overspending.

## Test Coverage

Tests are split by concern:

- `test/governance.test.ts`
- `test/voting.test.ts`
- `test/timelock.test.ts`
- `test/treasury.test.ts`

Coverage includes happy paths and edge cases: zero/quorum issues, ties/defeat behavior, double voting, delegation loops, timelock enforcement, execution expiry, and category over-allocation checks.

## Scripts

- `scripts/deploy.ts`: deployment and role initialization
- `scripts/seed-state.ts`: local seed state with members, stakes, votes, and proposal progression

## CI

GitHub Actions workflow is included at `.github/workflows/ci.yml`.
On every push and pull request, it runs:

- dependency install (`npm ci`)
- compile (`npm run build`)
- tests (`npm test`)

## Security Notes

See `SECURITY.md` for threat model and controls.
