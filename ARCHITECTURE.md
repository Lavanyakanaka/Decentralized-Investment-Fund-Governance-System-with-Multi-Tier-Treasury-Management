# Architecture

## Modules

## 1) Governance Core (`DAOGovernance`)

Responsibilities:

- Stake deposits and member role enablement
- Proposal creation and lifecycle state machine
- Weighted vote casting and receipt tracking
- Delegation and undelegation
- Timelock queueing and execution
- Emergency pause and guardian cancellation

## 2) Treasury Layer (`Treasury`)

Responsibilities:

- Category caps (HighConviction/Experimental/Operational)
- Per-category governance thresholds (approval + quorum)
- Timelock durations by category
- Reserved/spent accounting for safe execution

## 3) Voting Weight (`VotingPowerCalculator`)

Responsibilities:

- Converts stake to governance influence using square-root weighting.

## Data Flow

1. Member deposits ETH.
2. Member receives weighted base power and voter/proposer role when eligible.
3. Proposer creates proposal for recipient + amount + category.
4. Voting opens after delay; members/delegates cast weighted votes.
5. On success, proposal is queued with category timelock and reserved funds.
6. Executor executes after ETA (before grace period expiry).
7. Guardian may cancel suspicious proposals before execution.

## Proposal State Machine

`Pending -> Active -> (Succeeded | Defeated) -> (Queued) -> (Executed | Canceled | Expired)`

Rules:

- `Succeeded` requires both quorum and approval thresholds.
- `Queued` requires `Succeeded` and reserves category funds.
- `Expired` occurs when `block.timestamp > eta + gracePeriod`.

## Access Model

- `DEFAULT_ADMIN_ROLE`: role administration
- `VOTER_ROLE`: vote eligibility
- `PROPOSER_ROLE`: proposal eligibility (also subject to min weighted power)
- `EXECUTOR_ROLE`: queued proposal execution
- `GUARDIAN_ROLE`: emergency pause/unpause and cancellation
