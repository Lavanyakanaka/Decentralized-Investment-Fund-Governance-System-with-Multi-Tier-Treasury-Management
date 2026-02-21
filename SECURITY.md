# Security Considerations

## Threat Model

System protects against:

- Immediate malicious execution after governance approval
- Proposal spam from low-signal members
- Unauthorized execution/cancellation of proposals
- Delegation cycles causing power accounting issues
- Re-entrancy during treasury transfers

## Implemented Controls

1. **Timelock + Grace Window**
   - Successful proposals must wait category-specific delays before execution.
   - Expired proposals cannot execute after grace period.

2. **Role-Based Access Control**
   - `EXECUTOR_ROLE` required for execution.
   - `GUARDIAN_ROLE` required for cancellation and pause.

3. **Emergency Breakers**
   - Guardian can pause critical actions.
   - Guardian can cancel suspicious proposals in non-terminal states.

4. **Re-Entrancy Defense**
   - `execute` uses `nonReentrant` and updates state before external transfer.

5. **Weighted Voting**
   - Square-root weighting reduces concentration from very large deposits.

6. **Delegation Safety**
   - Delegation loops are prevented.
   - Delegation is non-transitive by design.

## Remaining Considerations for Production

- Add formal snapshoting/checkpoints for dynamic stake changes across long voting windows.
- Add explicit stake lock/unlock policy and withdrawal mechanics with anti-bribery controls.
- Add slither/static analysis + fuzz tests for adversarial edge cases.
- Add multisig + timelock governance over admin role actions.
