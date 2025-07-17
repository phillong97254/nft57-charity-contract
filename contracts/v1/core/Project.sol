// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/token/ERC721/ERC721Upgradeable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

// Interface for Fund_Contract to call claim function
interface IFund {
    function claim(uint256 fundId, address recipient, uint256 amount) external;
    function funds(uint256 fundId) external view returns (
        string memory owner,
        address token,
        uint256 amount,
        uint256 vesting,
        uint256 claimDelay,
        bool isPaused,
        uint256 depositedAmount,
        uint256 withdrawAmount
    );
}

/*
 Manages charity projects, members, claim requests, and token claims from Fund_Contract
 */
contract CharityProjectManager is
    Initializable,
    ReentrancyGuardUpgradeable,
    OwnableUpgradeable,
    ERC721Upgradeable
{
    using SafeERC20 for IERC20;

    // Struct to store project information
    struct Project {
        uint256 projectId; // Unique project ID
        string projectName; // Project name
        address manager; // Project manager address
        uint256 fundId; // Associated fund ID from FundContract
        bool isActive; // Project status
        mapping(address => bool) members; // Mapping of project members
        mapping(address => uint256) memberTokenId; // Mapping of member addresses to NFT token IDs
    }

    // Struct to store claim request information
    struct Claim {
        uint256 claimId; // Unique claim ID
        address claimant; // Address of the claimant
        uint256 fundId; // Associated fund ID
        uint256 amount; // Requested token amount
        string status; // Status: "Pending", "Processing", "Approved", "Rejected"
        string proofHash; // Hash of proof document
    }

    // Mappings and variables
    mapping(uint256 => Project) private projects; // Mapping of project ID to Project
    mapping(uint256 => Claim[]) public projectClaims; // Mapping of project ID to array of claims
    uint256 private _projectIdCounter; // Counter for project IDs
    uint256 private _tokenIdCounter; // Counter for NFT token IDs
    uint256 private _claimIdCounter; // Counter for claim IDs
    address public fundContractAddress; // Address of FundContract
    mapping(address => bool) public approvers; // Mapping of authorized approvers

    // Events
    event ProjectCreated(uint256 indexed projectId, string projectName, address manager, uint256 fundId);
    event MemberAdded(uint256 indexed projectId, address member, uint256 tokenId);
    event MemberRemoved(uint256 indexed projectId, address member, uint256 tokenId);
    event NFTBurned(uint256 indexed tokenId, address member);
    event ClaimCreated(uint256 indexed projectId, uint256 claimId, address claimant, uint256 fundId, uint256 amount);
    event ClaimStatusUpdated(uint256 indexed projectId, uint256 claimId, string status, string proofHash);
    event FundsClaimed(uint256 indexed projectId, uint256 claimId, address recipient, uint256 amount);
    event ApproverAdded(address indexed approver);
    event ApproverRemoved(address indexed approver);

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    /**
     * @dev Initializes the contract
     * @param name NFT name
     * @param symbol NFT symbol
     * @param _fundContractAddress Address of the FundContract
     */
    function initialize(string memory name, string memory symbol, address _fundContractAddress) 
        public 
        initializer 
    {
        __ReentrancyGuard_init();
        __Ownable_init(msg.sender);
        __ERC721_init(name, symbol);
        fundContractAddress = _fundContractAddress;
        _projectIdCounter = 0;
        _tokenIdCounter = 0;
        _claimIdCounter = 0;
    }

    /**
     * @dev Modifier: Restricts function to project manager
     * @param projectId Project ID
     */
    modifier onlyProjectManager(uint256 projectId) {
        require(msg.sender == projects[projectId].manager, "Only project manager can perform this action");
        _;
    }

    /**
     * @dev Modifier: Restricts function to authorized approvers
     */
    modifier onlyApprover() {
        require(approvers[msg.sender], "Only approver can perform this action");
        _;
    }

    /**
     * @dev Creates a new charity project
     * @param projectName Name of the project
     * @param manager Address of the project manager
     * @param fundId Fund ID from FundContract
     */
    function createProject(string memory projectName, address manager, uint256 fundId) 
        external 
        onlyOwner 
    {
        require(bytes(projectName).length > 0, "Project name cannot be empty");
        require(manager != address(0), "Invalid manager address");
        (, , , , , bool isPaused, ,) = IFund(fundContractAddress).funds(fundId);
        require(!isPaused, "Fund is paused");

        _projectIdCounter++;
        uint256 projectId = _projectIdCounter;
        Project storage project = projects[projectId];
        project.projectId = projectId;
        project.projectName = projectName;
        project.manager = manager;
        project.fundId = fundId;
        project.isActive = true;

        emit ProjectCreated(projectId, projectName, manager, fundId);
    }

    /**
     * @dev Adds a member to a project and mints an NFT
     * @param projectId Project ID
     * @param member Address of the member
     */
    function addMember(uint256 projectId, address member) 
        external 
        onlyProjectManager(projectId) 
    {
        Project storage project = projects[projectId];
        require(project.projectId != 0, "Project does not exist");
        require(project.isActive, "Project is not active");
        require(!project.members[member], "Member already exists");
        require(member != address(0), "Invalid member address");

        _tokenIdCounter++;
        uint256 newTokenId = _tokenIdCounter;
        _mint(member, newTokenId);
        project.members[member] = true;
        project.memberTokenId[member] = newTokenId;

        emit MemberAdded(projectId, member, newTokenId);
    }

    /**
     * @dev Removes a member from a project and burns their NFT
     * @param projectId Project ID
     * @param member Address of the member
     */
    function removeMember(uint256 projectId, address member) 
        external 
        onlyProjectManager(projectId) 
    {
        Project storage project = projects[projectId];
        require(project.projectId != 0, "Project does not exist");
        require(project.isActive, "Project is not active");
        require(project.members[member], "Member does not exist");
        uint256 tokenId = project.memberTokenId[member];
        require(_exists(tokenId), "NFT does not exist");

        project.members[member] = false;
        project.memberTokenId[member] = 0;
        _burn(tokenId);

        emit MemberRemoved(projectId, member, tokenId);
        emit NFTBurned(tokenId, member);
    }

    /**
     * @dev Adds an approver
     * @param approver Address of the approver
     */
    function addApprover(address approver) 
        external 
        onlyOwner 
    {
        require(!approvers[approver], "Approver already exists");
        require(approver != address(0), "Invalid approver address");
        approvers[approver] = true;
        emit ApproverAdded(approver);
    }

    /**
     * @dev Removes an approver
     * @param approver Address of the approver
     */
    function removeApprover(address approver) 
        external 
        onlyOwner 
    {
        require(approvers[approver], "Approver does not exist");
        approvers[approver] = false;
        emit ApproverRemoved(approver);
    }

    /**
     * @dev Creates a claim request
     * @param projectId Project ID
     * @param amount Token amount to claim
     */
    function createClaim(uint256 projectId, uint256 amount) 
        external 
        nonReentrant 
    {
        Project storage project = projects[projectId];
        require(project.projectId != 0, "Project does not exist");
        require(project.isActive, "Project is not active");
        require(project.members[msg.sender], "Not a project member");
        require(amount > 0, "Amount must be greater than 0");

        (, , , , , bool isPaused, uint256 depositedAmount, uint256 withdrawAmount) = 
            IFund(fundContractAddress).funds(project.fundId);
        require(!isPaused, "Fund is paused");
        require(depositedAmount >= withdrawAmount + amount, "Insufficient fund balance");

        _claimIdCounter++;
        uint256 claimId = _claimIdCounter;
        projectClaims[projectId].push(Claim({
            claimId: claimId,
            claimant: msg.sender,
            fundId: project.fundId,
            amount: amount,
            status: "Pending",
            proofHash: ""
        }));

        emit ClaimCreated(projectId, claimId, msg.sender, project.fundId, amount);
    }

    /**
     * @dev Updates claim status and proof hash
     * @param projectId Project ID
     * @param claimId Claim ID
     * @param status New status ("Pending", "Processing", "Approved", "Rejected")
     * @param proofHash Hash of proof document
     */
    function updateClaimStatus(uint256 projectId, uint256 claimId, string memory status, string memory proofHash) 
        external 
        onlyApprover 
    {
        Claim[] storage claims = projectClaims[projectId];
        require(claims.length > claimId, "Claim does not exist");
        require(
            keccak256(abi.encodePacked(status)) == keccak256(abi.encodePacked("Pending")) ||
            keccak256(abi.encodePacked(status)) == keccak256(abi.encodePacked("Processing")) ||
            keccak256(abi.encodePacked(status)) == keccak256(abi.encodePacked("Approved")) ||
            keccak256(abi.encodePacked(status)) == keccak256(abi.encodePacked("Rejected")),
            "Invalid status"
        );

        claims[claimId].status = status;
        if (bytes(proofHash).length > 0) {
            claims[claimId].proofHash = proofHash;
        }

        emit ClaimStatusUpdated(projectId, claimId, status, proofHash);
    }

    /**
     * @dev Processes a claim by calling FundContract's claim function and updating proof
     * @param projectId Project ID
     * @param claimId Claim ID
     * @param proofHash Hash of proof document
     */
    function processClaim(uint256 projectId, uint256 claimId, string memory proofHash) 
        external 
        onlyApprover 
        nonReentrant 
    {
        Claim[] storage claims = projectClaims[projectId];
        require(claims.length > claimId, "Claim does not exist");
        require(
            keccak256(abi.encodePacked(claims[claimId].status)) == keccak256(abi.encodePacked("Pending")),
            "Claim not pending"
        );

        Project storage project = projects[projectId];
        require(project.projectId != 0, "Project does not exist");
        require(project.isActive, "Project is not active");

        // Update claim status to Processing
        claims[claimId].status = "Processing";
        if (bytes(proofHash).length > 0) {
            claims[claimId].proofHash = proofHash;
        }

        // Call claim function from FundContract
        IFund(fundContractAddress).claim(
            claims[claimId].fundId,
            claims[claimId].claimant,
            claims[claimId].amount
        );

        // Update claim status to Approved
        claims[claimId].status = "Approved";
        emit FundsClaimed(projectId, claimId, claims[claimId].claimant, claims[claimId].amount);
        emit ClaimStatusUpdated(projectId, claimId, "Approved", proofHash);
    }

    /**
     * @dev Gets claim details
     * @param projectId Project ID
     * @param claimId Claim ID
     * @return claimant, amount, status, proofHash
     */
    function getClaim(uint256 projectId, uint256 claimId) 
        external 
        view 
        returns (address claimant, uint256 amount, string memory status, string memory proofHash) 
    {
        Claim[] storage claims = projectClaims[projectId];
        require(claims.length > claimId, "Claim does not exist");
        Claim memory claim = claims[claimId];
        return (claim.claimant, claim.amount, claim.status, claim.proofHash);
    }

    /**
     * @dev Gets project details
     * @param projectId Project ID
     * @return projectName, manager, fundId, isActive
     */
    function getProject(uint256 projectId) 
        external 
        view 
        returns (string memory projectName, address manager, uint256 fundId, bool isActive) 
    {
        Project storage project = projects[projectId];
        require(project.projectId != 0, "Project does not exist");
        return (project.projectName, project.manager, project.fundId, project.isActive);
    }

    /**
     * @dev Checks if an address is a project member
     * @param projectId Project ID
     * @param member Member address
     * @return bool Whether the address is a member
     */
    function isMember(uint256 projectId, address member) 
        external 
        view 
        returns (bool) 
    {
        Project storage project = projects[projectId];
        return project.members[member];
    }

    /**
     * @dev Overrides ERC721 _burn function
     * @param tokenId Token ID to burn
     */
    function _burn(uint256 tokenId) internal override {
        super._burn(tokenId);
    }
}