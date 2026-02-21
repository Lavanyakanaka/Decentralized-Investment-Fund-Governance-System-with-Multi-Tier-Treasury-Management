import { ethers } from "hardhat";

async function moveTime(seconds: number) {
  await ethers.provider.send("evm_increaseTime", [seconds]);
  await ethers.provider.send("evm_mine", []);
}

async function main() {
  const signers = await ethers.getSigners();
  const [deployer, guardian, executor, ...members] = signers;

  const governanceFactory = await ethers.getContractFactory("DAOGovernance");
  const governance = await governanceFactory.deploy(
    30,
    600,
    3,
    86400,
    deployer.address,
    guardian.address,
    executor.address
  );
  await governance.waitForDeployment();

  const depositValues = [
    "120", "85", "60", "40", "30", "25", "20", "15", "10", "8"
  ];

  for (let i = 0; i < depositValues.length; i++) {
    await governance
      .connect(members[i])
      .deposit({ value: ethers.parseEther(depositValues[i]) });
  }

  const recipientA = members[10]?.address ?? deployer.address;
  const recipientB = members[11]?.address ?? guardian.address;

  const tx1 = await governance
    .connect(members[0])
    .propose(0, recipientA, ethers.parseEther("20"), "High conviction: Protocol Alpha");
  await tx1.wait();

  const tx2 = await governance
    .connect(members[1])
    .propose(1, recipientB, ethers.parseEther("6"), "Experimental: Tooling Beta");
  await tx2.wait();

  const tx3 = await governance
    .connect(members[2])
    .propose(2, recipientA, ethers.parseEther("1"), "Operational: Audit retainer");
  await tx3.wait();

  await moveTime(40);

  await governance.connect(members[0]).castVote(1, 1);
  await governance.connect(members[1]).castVote(1, 1);
  await governance.connect(members[2]).castVote(1, 1);
  await governance.connect(members[3]).castVote(1, 0);

  await governance.connect(members[1]).castVote(2, 1);
  await governance.connect(members[4]).castVote(2, 1);
  await governance.connect(members[5]).castVote(2, 1);

  await governance.connect(members[2]).castVote(3, 1);
  await governance.connect(members[6]).castVote(3, 1);

  await moveTime(620);

  await governance.queue(1);
  await governance.queue(2);
  await governance.queue(3);

  await moveTime(86410);
  await governance.connect(executor).execute(3);

  console.log("Seed complete");
  console.log("Governance:", await governance.getAddress());
  console.log("Proposals 1 and 2 queued, proposal 3 executed");
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});