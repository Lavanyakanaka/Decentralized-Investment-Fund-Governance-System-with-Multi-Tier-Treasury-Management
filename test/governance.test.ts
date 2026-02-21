import { expect } from "chai";
import { ethers } from "hardhat";
import {
  createActiveProposal,
  deployGovernanceFixture,
  increaseTime,
  seedMembers
} from "./helpers";

describe("Governance lifecycle", function () {
  it("creates proposal only for members with sufficient weighted power", async function () {
    const { governance, signers, config } = await deployGovernanceFixture();

    await governance
      .connect(signers.alice)
      .deposit({ value: ethers.parseEther("0.01") });

    await expect(
      governance
        .connect(signers.alice)
        .propose(2, signers.bob.address, ethers.parseEther("0.001"), "tiny")
    ).to.be.revertedWithCustomError(governance, "InsufficientProposerPower");

    await governance
      .connect(signers.alice)
      .deposit({ value: ethers.parseEther("20") });

    await expect(
      governance
        .connect(signers.alice)
        .propose(2, signers.bob.address, ethers.parseEther("1"), "ops")
    )
      .to.emit(governance, "ProposalCreated")
      .withArgs(
        1,
        signers.alice.address,
        2,
        ethers.parseEther("1"),
        signers.bob.address,
        anyValue,
        anyValue,
        "ops"
      );

    await increaseTime(config.votingDelay + 1);
    expect(await governance.getProposalState(1)).to.equal(1);
  });

  it("moves proposal through active -> succeeded -> queued -> executed", async function () {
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
      "ops cost",
      config.votingDelay
    );

    await governance.connect(signers.alice).castVote(1, 1);
    await governance.connect(signers.bob).castVote(1, 1);
    await governance.connect(signers.carol).castVote(1, 1);

    await increaseTime(config.votingPeriod + 1);
    expect(await governance.getProposalState(1)).to.equal(2);

    await governance.queue(1);
    expect(await governance.getProposalState(1)).to.equal(4);

    await increaseTime(24 * 60 * 60 + 1);
    await expect(governance.connect(signers.executor).execute(1)).to.emit(
      governance,
      "ProposalExecuted"
    );

    expect(await governance.getProposalState(1)).to.equal(5);
  });

  it("marks proposal as defeated when approval threshold is not met", async function () {
    const { governance, signers, config } = await deployGovernanceFixture();
    await seedMembers(governance, [signers.alice, signers.bob, signers.carol, signers.dave]);

    await createActiveProposal(
      governance,
      signers.alice,
      0,
      signers.bob.address,
      "5",
      "large deal",
      config.votingDelay
    );

    await governance.connect(signers.alice).castVote(1, 1);
    await governance.connect(signers.bob).castVote(1, 0);
    await increaseTime(config.votingPeriod + 1);
    expect(await governance.getProposalState(1)).to.equal(3);
  });
});

const anyValue = () => true;