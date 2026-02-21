import { ethers } from "hardhat";

async function main() {
  const [deployer, guardian, executor] = await ethers.getSigners();

  const votingDelay = 60; // 1 minute
  const votingPeriod = 2 * 24 * 60 * 60; // 2 days
  const minProposerPower = 3;
  const gracePeriod = 3 * 24 * 60 * 60; // 3 days

  const governanceFactory = await ethers.getContractFactory("DAOGovernance");
  const governance = await governanceFactory.deploy(
    votingDelay,
    votingPeriod,
    minProposerPower,
    gracePeriod,
    deployer.address,
    guardian.address,
    executor.address
  );

  await governance.waitForDeployment();
  const address = await governance.getAddress();

  console.log("DAOGovernance deployed at:", address);
  console.log("Admin:", deployer.address);
  console.log("Guardian:", guardian.address);
  console.log("Executor:", executor.address);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});