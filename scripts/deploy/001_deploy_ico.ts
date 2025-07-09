import { ethers, upgrades, network, run } from "hardhat";
import { MerkleTree } from "merkletreejs";
import keccak256 from "keccak256";

async function main() {
    const [deployer] = await ethers.getSigners();
    console.log(`Deploying contracts with the account: ${deployer.address}`);
    console.log(`Network: ${network.name}`);

    // ICO Configuration
    const treasury = deployer.address;
    const minDeposit = ethers.parseEther("0.1");
    const maxDeposit = ethers.parseEther("10");

    const currentTime = Math.floor(Date.now() / 1000);
    const startTime = currentTime + 3600;
    const endTime = startTime + 86400 * 7;

    const depositWhitelist = [
        deployer.address,
        "0x85d8dcbAdfF0B78DA3775b1191c829C84b093678",
    ];

    const depositLeaves = depositWhitelist.map(addr => keccak256(addr));
    const depositMerkleTree = new MerkleTree(depositLeaves, keccak256, { sortPairs: true });
    const merkleRootDeposit = depositMerkleTree.getHexRoot();

    console.log("\nDeploying Mock ERC20 tokens for testing...");

    const paymentTokenAddress = "0x337610d27c682E347C9cD60BD4b3b107C9d34dDd";
    console.log(`Payment Token (MockERC20) deployed to: ${paymentTokenAddress}`);

    const rewardTokenAddress = "0x5950039B5a7786E5bdF1c6a9d135788942A3564e";
    console.log(`Reward Token (MockERC20) deployed to: ${rewardTokenAddress}`);

    console.log("\nDeploying ICO contract...");

    // Deploy ICO contract using upgrades proxy
    const ICO = await ethers.getContractFactory("ICO");
    const icoProxy = await upgrades.deployProxy(
        ICO,
        [
            merkleRootDeposit,
            startTime,
            endTime,
            paymentTokenAddress,
            rewardTokenAddress,
            treasury,
            minDeposit,
            maxDeposit
        ],
        {
            initializer: "initialize",
            kind: "transparent",
        }
    );

    await icoProxy.waitForDeployment();
    const icoProxyAddress = await icoProxy.getAddress();
    console.log(`ICO Proxy deployed to: ${icoProxyAddress}`);

    const icoImplementationAddress = await upgrades.erc1967.getImplementationAddress(icoProxyAddress);
    console.log(`ICO Implementation deployed to: ${icoImplementationAddress}`);

    const icoAdminAddress = await upgrades.erc1967.getAdminAddress(icoProxyAddress);
    console.log(`ProxyAdmin for ICO deployed to: ${icoAdminAddress}`);

    console.log("\n=== Deployment Summary ===");
    console.log(JSON.stringify({
        network: network.name,
        icoProxy: icoProxyAddress,
        icoImplementation: icoImplementationAddress,
        icoProxyAdmin: icoAdminAddress,
        paymentToken: paymentTokenAddress,
        rewardToken: rewardTokenAddress,
        deployer: deployer.address,
        icoConfiguration: {
            treasury: treasury,
            startTime: startTime,
            endTime: endTime,
            startTimeReadable: new Date(startTime * 1000).toISOString(),
            endTimeReadable: new Date(endTime * 1000).toISOString(),
            minDeposit: ethers.formatEther(minDeposit),
            maxDeposit: ethers.formatEther(maxDeposit),
            merkleRootDeposit: merkleRootDeposit,
            depositWhitelistCount: depositWhitelist.length,
        },
        deployedAt: new Date().toISOString()
    }, null, 2));

    // Generate merkle proofs for easy testing
    console.log("\n=== Merkle Proofs for Testing ===");
    console.log("Deposit proof for deployer:", depositMerkleTree.getHexProof(keccak256(deployer.address)));

    if (network.name !== "hardhat" && network.name !== "localhost") {
        console.log("\nVerifying contracts on Etherscan/BSCScan...");
        console.log("Waiting for 30 seconds before starting verification to allow propagation...");
        await new Promise(resolve => setTimeout(resolve, 30000));

        try {
            console.log(`Verifying ICO Implementation contract at ${icoImplementationAddress}...`);
            await run("verify:verify", {
                address: icoImplementationAddress,
                constructorArguments: [],
            });
            console.log("✓ ICO Implementation contract verified.");
        } catch (error) {
            console.error("Error verifying ICO implementation contract:", error);
        }

        try {
            console.log(`Verifying ProxyAdmin contract at ${icoAdminAddress}...`);
            await run("verify:verify", {
                address: icoAdminAddress,
            });
            console.log("✓ ProxyAdmin contract verified.");
        } catch (error) {
            console.error("Error verifying ProxyAdmin contract:", error);
        }

        console.log(`Attempting to verify ICO Proxy contract at ${icoProxyAddress}...`);
        try {
            await run("verify:verify", {
                address: icoProxyAddress,
            });
            console.log("✓ ICO Proxy contract verified/attempted.");
        } catch (error) {
            console.error("Error verifying ICO proxy contract:", error);
        }

        console.log("\nVerification process complete. Please check scanner.");
        const scannerUrl = network.name === 'bsc' ? 'bscscan.com' :
            network.name === 'bsc-testnet' ? 'testnet.bscscan.com' :
                network.name === 'ethereum' ? 'etherscan.io' :
                    network.name === 'sepolia' ? 'sepolia.etherscan.io' : 'etherscan.io';

        console.log(`ICO Proxy: https://${scannerUrl}/address/${icoProxyAddress}#code`);
        console.log(`ICO Implementation: https://${scannerUrl}/address/${icoImplementationAddress}#code`);
        console.log(`Payment Token: https://${scannerUrl}/address/${paymentTokenAddress}#code`);
        console.log(`Reward Token: https://${scannerUrl}/address/${rewardTokenAddress}#code`);
    }

    console.log("\n🎉 ICO Transparent Proxy deployment completed!");
    console.log("\n📝 Next steps:");
    console.log(`   - Interact with the ICO proxy at: ${icoProxyAddress}`);
    console.log(`   - Payment token address: ${paymentTokenAddress}`);
    console.log(`   - Reward token address: ${rewardTokenAddress}`);
    console.log(`   - ICO starts at: ${new Date(startTime * 1000).toLocaleString()}`);
    console.log(`   - ICO ends at: ${new Date(endTime * 1000).toLocaleString()}`);
    console.log("   - Use the merkle proofs above for testing deposits and releases");
    console.log("   - Remember to enable claim after ICO ends using setClaim(true)");
}

main()
    .then(() => process.exit(0))
    .catch((error) => {
        console.error(error);
        process.exit(1);
    });