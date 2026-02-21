import { expect } from "chai";
import { ethers } from "hardhat";
import {
  createActiveProposal,
  deployGovernanceFixture,
  increaseTime,
  seedMembers
} from "./helpers";

describe("Voting and delegation", function () {
  it("uses square-root weighted voting power", async function () {
    const { governance, signers } = await deployGovernanceFixture();
    await governance
      .connect(signers.alice)
      .deposit({ value: ethers.parseEther("100") });
    await governance
      .connect(signers.bob)
      .deposit({ value: ethers.parseEther("25") });

    const alicePower = await governance.getVotingPower(signers.alice.address);
    const bobPower = await governance.getVotingPower(signers.bob.address);

    expect(alicePower).to.be.gt(bobPower);
    expect(alicePower).to.not.equal(bobPower * 4n);
  });

  it("allows delegation and includes delegated power in vote weight", async function () {
    const { governance, signers, config } = await deployGovernanceFixture();
    await seedMembers(governance, [signers.alice, signers.bob, signers.carol]);

    const before = await governance.getVotingPower(signers.bob.address);
    await governance.connect(signers.alice).delegate(signers.bob.address);
    const after = await governance.getVotingPower(signers.bob.address);
    expect(after).to.be.gt(before);

    await createActiveProposal(
      governance,
      signers.bob,
      2,
      signers.carol.address,
      "1",
      "ops",
      config.votingDelay
    );

    await governance.connect(signers.bob).castVote(1, 1);
    const receipt = await governance.getReceipt(1, signers.bob.address);
    expect(receipt.votes).to.equal(after);
  });

  it("prevents double voting and prevents delegation loops", async function () {
    const { governance, signers, config } = await deployGovernanceFixture();
    await seedMembers(governance, [signers.alice, signers.bob, signers.carol]);

    await createActiveProposal(
      governance,
      signers.alice,
      2,
      signers.bob.address,
      "1",
      "ops",
      config.votingDelay
    );

    await governance.connect(signers.alice).castVote(1, 1);
    await expect(governance.connect(signers.alice).castVote(1, 0)).to.be.revertedWithCustomError(
      governance,
      "AlreadyVoted"
    );

    await governance.connect(signers.alice).delegate(signers.bob.address);
    await expect(governance.connect(signers.bob).delegate(signers.alice.address)).to.be.revertedWithCustomError(
      governance,
      "DelegateLoop"
    );
  });

  it("rejects voting outside active window", async function () {
    const { governance, signers, config } = await deployGovernanceFixture();
    await seedMembers(governance, [signers.alice, signers.bob]);

    await governance
      .connect(signers.alice)
      .propose(2, signers.bob.address, ethers.parseEther("1"), "ops");

    await expect(governance.connect(signers.alice).castVote(1, 1)).to.be.revertedWithCustomError(
      governance,
      "VotingNotStarted"
    );

    await increaseTime(config.votingDelay + config.votingPeriod + 2);
    await expect(governance.connect(signers.alice).castVote(1, 1)).to.be.revertedWithCustomError(
      governance,
      "VotingClosed"
    );
  });
});