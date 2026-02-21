import { ethers } from "hardhat";

export async function increaseTime(seconds: number) {
  await ethers.provider.send("evm_increaseTime", [seconds]);
  await ethers.provider.send("evm_mine", []);
}

export async function deployGovernanceFixture() {
  const signers = await ethers.getSigners();
  const [admin, guardian, executor, alice, bob, carol, dave, erin] = signers;

  const votingDelay = 5;
  const votingPeriod = 300;
  const minProposerPower = 3;
  const gracePeriod = 200;

  const factory = await ethers.getContractFactory("DAOGovernance");
  const governance = await factory.deploy(
    votingDelay,
    votingPeriod,
    minProposerPower,
    gracePeriod,
    admin.address,
    guardian.address,
    executor.address
  );
  await governance.waitForDeployment();

  return {
    governance,
    signers: { admin, guardian, executor, alice, bob, carol, dave, erin },
    config: { votingDelay, votingPeriod, minProposerPower, gracePeriod }
  };
}

export async function seedMembers(governance: any, members: any[]) {
  const amounts = ["100", "64", "36", "25", "16", "9"];
  for (let i = 0; i < members.length; i++) {
    await governance
      .connect(members[i])
      .deposit({ value: ethers.parseEther(amounts[i] || "5") });
  }
}

export async function createActiveProposal(
  governance: any,
  proposer: any,
  proposalType: number,
  recipient: string,
  amountEth: string,
  description: string,
  votingDelay: number
) {
  await governance
    .connect(proposer)
    .propose(proposalType, recipient, ethers.parseEther(amountEth), description);
  await increaseTime(votingDelay + 1);
}