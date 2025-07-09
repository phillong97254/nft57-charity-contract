import { MerkleTree } from "merkletreejs";
import keccak256 from "keccak256";

const depositWhitelist = ['0xd9159d8085117044d72C3f98c4e8377c40E51D22', '0x85d8dcbAdfF0B78DA3775b1191c829C84b093678', '0x91E3635402B907E72936392f1cDaE87a8944Dfd7', '0x5Be330EEa12aC8AEe0E2a041A8f3B9C3dCe4d9C9', '0xE9591EdC30aa26e8fecac618BCE9e27d536F299B', '0xAA2F52b412Cc854B306b769A10a5579E2e5097Cd', '0xe314af64dd1bdcd09215f0d4b6b429fc02927fd5', '0x0CefcAf9Df146860c02E1E090347dD28793e760B',];

function generateMerkleProofs() {
    console.log("=== Generating Merkle Proofs ===\n");

    // 1. Generate Deposit Merkle Tree
    const depositLeaves = depositWhitelist.map(addr => keccak256(addr));
    const depositMerkleTree = new MerkleTree(depositLeaves, keccak256, { sortPairs: true });
    const depositMerkleRoot = depositMerkleTree.getHexRoot();

    console.log("Deposit Merkle Root:", depositMerkleRoot);
    console.log("Deposit Whitelist:");
    depositWhitelist.forEach((address, index) => {
        const proof = depositMerkleTree.getHexProof(keccak256(address));
        console.log(`  ${index + 1}. Address: ${address}`);
        console.log(`     Proof: [${proof.map(p => `"${p}"`).join(", ")}]`);
        console.log(`     Proof Length: ${proof.length}`);

        // Verify proof
        const isValid = depositMerkleTree.verify(proof, keccak256(address), depositMerkleRoot);
        console.log(`     Valid: ${isValid}\n`);
    });
}

if (require.main === module) {
    generateMerkleProofs();
}

export { generateMerkleProofs, depositWhitelist };