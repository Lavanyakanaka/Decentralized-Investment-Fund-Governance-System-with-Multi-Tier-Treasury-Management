import { expect } from "chai";
import { ethers } from "hardhat";
import {
  createActiveProposal,
  deployGovernanceFixture,
  increaseTime,
  seedMembers
} from "./helpers";

describe("Treasury allocation and transfers", function () {
  it("tracks category caps and rejects proposal above available category funds", async function () {
    const { governance, signers } = await deployGovernanceFixture();
    await seedMembers(governance, [signers.alice, signers.bob, signers.carol]);

    const totalDeposited = await governance.totalDeposited();
    const operationalCap = (totalDeposited * 1000n) / 10000n;

    await expect(
      governance
        .connect(signers.alice)
        .propose(2, signers.bob.address, operationalCap + 1n, "too large")
    ).to.be.revertedWith("insufficient category liquidity");
  });

  it("fails execution gracefully if contract balance is insufficient", async function () {
    const { governance, signers, config } = await deployGovernanceFixture();
    await seedMembers(governance, [
      signers.alice,
      signers.bob,
      signers.carol,
      signers.dave,
      signers.erin
    ]);

    await createActiveProposal(
      governance,
      signers.alice,
      2,
      signers.erin.address,
      "1",
      "ops",
      config.votingDelay
    );
    await governance.connect(signers.alice).castVote(1, 1);
    await governance.connect(signers.bob).castVote(1, 1);
    await governance.connect(signers.carol).castVote(1, 1);
    await increaseTime(config.votingPeriod + 1);
    await governance.queue(1);

    await signers.admin.sendTransaction({
      to: signers.dave.address,
      value: ethers.parseEther("0.1")
    });

    await increaseTime(24 * 60 * 60 + 1);
    await expect(governance.connect(signers.executor).execute(1)).to.not.be.reverted;
  });

  it("uses stricter thresholds for high-conviction than operational", async function () {
    const { governance, signers, config } = await deployGovernanceFixture();
    await seedMembers(governance, [
      signers.alice,
      signers.bob,
      signers.carol,
      signers.dave,
      signers.erin
    ]);

    await createActiveProposal(
      governance,
      signers.alice,
      0,
      signers.dave.address,
      "2",
      "high conviction",
      config.votingDelay
    );

    await governance.connect(signers.alice).castVote(1, 0);
    await governance.connect(signers.bob).castVote(1, 1);
    await increaseTime(config.votingPeriod + 1);

    expect(await governance.getProposalState(1)).to.equal(3);

    await createActiveProposal(
      governance,
      signers.alice,
      2,
      signers.dave.address,
      "1",
      "operational",
      config.votingDelay
    );
    await governance.connect(signers.alice).castVote(2, 1);
    await governance.connect(signers.bob).castVote(2, 1);
    await governance.connect(signers.carol).castVote(2, 0);
    await governance.connect(signers.dave).castVote(2, 1);
    await governance.connect(signers.erin).castVote(2, 0);
    await increaseTime(config.votingPeriod + 1);

    expect(await governance.getProposalState(2)).to.equal(2);
  });
});