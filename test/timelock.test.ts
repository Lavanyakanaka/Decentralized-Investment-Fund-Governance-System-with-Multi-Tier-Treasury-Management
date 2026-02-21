import { expect } from "chai";
import {
  createActiveProposal,
  deployGovernanceFixture,
  increaseTime,
  seedMembers
} from "./helpers";

describe("Timelock and execution", function () {
  it("blocks execution before timelock and allows after delay", async function () {
    const { governance, signers, config } = await deployGovernanceFixture();
    await seedMembers(governance, [
      signers.alice,
      signers.bob,
      signers.carol,
      signers.dave
    ]);

    await createActiveProposal(
      governance,
      signers.alice,
      2,
      signers.dave.address,
      "1",
      "ops",
      config.votingDelay
    );
    await governance.connect(signers.alice).castVote(1, 1);
    await governance.connect(signers.bob).castVote(1, 1);
    await governance.connect(signers.carol).castVote(1, 1);
    await increaseTime(config.votingPeriod + 1);

    await governance.queue(1);

    await expect(governance.connect(signers.executor).execute(1)).to.be.revertedWithCustomError(
      governance,
      "TimelockNotExpired"
    );

    await increaseTime(24 * 60 * 60 + 2);
    await expect(governance.connect(signers.executor).execute(1)).to.emit(
      governance,
      "ProposalExecuted"
    );
  });

  it("allows guardian cancellation during queue", async function () {
    const { governance, signers, config } = await deployGovernanceFixture();
    await seedMembers(governance, [signers.alice, signers.bob, signers.carol]);

    await createActiveProposal(
      governance,
      signers.alice,
      1,
      signers.dave.address,
      "2",
      "experimental",
      config.votingDelay
    );
    await governance.connect(signers.alice).castVote(1, 1);
    await governance.connect(signers.bob).castVote(1, 1);
    await governance.connect(signers.carol).castVote(1, 1);
    await increaseTime(config.votingPeriod + 1);

    await governance.queue(1);
    await governance.connect(signers.guardian).cancel(1);
    expect(await governance.getProposalState(1)).to.equal(6);
  });

  it("marks queued proposal as expired after grace period", async function () {
    const { governance, signers, config } = await deployGovernanceFixture();
    await seedMembers(governance, [
      signers.alice,
      signers.bob,
      signers.carol,
      signers.dave
    ]);

    await createActiveProposal(
      governance,
      signers.alice,
      2,
      signers.dave.address,
      "1",
      "ops",
      config.votingDelay
    );
    await governance.connect(signers.alice).castVote(1, 1);
    await governance.connect(signers.bob).castVote(1, 1);
    await governance.connect(signers.carol).castVote(1, 1);
    await increaseTime(config.votingPeriod + 1);
    await governance.queue(1);

    await increaseTime(24 * 60 * 60 + config.gracePeriod + 5);
    expect(await governance.getProposalState(1)).to.equal(7);

    await governance.releaseExpiredReservation(1);
  });
});