// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";

// Interface for FundContract to call claim function
interface IFundContract {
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

/**
 * @title ClaimControl
 * @dev Manages pausing and unpausing of token claims for funds in FundContract
 */
contract ClaimControl is
    Initializable,
    ReentrancyGuardUpgradeable,
    OwnableUpgradeable
{
    // Mapping to store claim pause status for each fund
    mapping(uint256 => bool) public isClaimPaused;
    // Address of FundContract
    address public fundContractAddress;
    // Mapping of authorized approvers
    mapping(address => bool) public approvers;

    // Events
    event ClaimPaused(uint256 indexed fundId, address indexed initiator);
    event ClaimUnpaused(uint256 indexed fundId, address indexed initiator);
    event ApproverAdded(address indexed approver);
    event ApproverRemoved(address indexed approver);
    event TokensClaimed(uint256 indexed fundId, address indexed recipient, uint256 amount);

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    /**
     * @dev Initializes the contract
     * @param _fundContractAddress Address of the FundContract
     */
    function initialize(address _fundContractAddress) 
        public 
        initializer 
    {
        __ReentrancyGuard_init();
        __Ownable_init(msg.sender);
        fundContractAddress = _fundContractAddress;
    }

    /**
     * @dev Modifier: Restricts function to owner or approvers
     */
    modifier onlyOwnerOrApprover() {
        require(msg.sender == owner() || approvers[msg.sender], "Only owner or approver can perform this action");
        _;
    }

    /**
     * @dev Adds an approver
     * @param approver Address of the approver
     */
    function addApprover(address approver) 
        external 
        onlyOwner 
    {
        require(approver != address(0), "Invalid approver address");
        require(!approvers[approver], "Approver already exists");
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
     * @dev Pauses token claiming for a specific fund
     * @param fundId Fund ID from FundContract
     */
    function pauseClaim(uint256 fundId) 
        external 
        onlyOwnerOrApprover 
    {
        (, , , , , bool isFundPaused, ,) = IFundContract(fundContractAddress).funds(fundId);
        require(!isFundPaused, "Fund is already paused in FundContract");
        require(!isClaimPaused[fundId], "Claim is already paused");

        isClaimPaused[fundId] = true;
        emit ClaimPaused(fundId, msg.sender);
    }

    /**
     * @dev Unpauses token claiming for a specific fund
     * @param fundId Fund ID from FundContract
     */
    function unpauseClaim(uint256 fundId) 
        external 
        onlyOwnerOrApprover 
    {
        (, , , , , bool isFundPaused, ,) = IFundContract(fundContractAddress).funds(fundId);
        require(!isFundPaused, "Fund is paused in FundContract");
        require(isClaimPaused[fundId], "Claim is not paused");

        isClaimPaused[fundId] = false;
        emit ClaimUnpaused(fundId, msg.sender);
    }

    /**
     * @dev Claims tokens from FundContract for a recipient
     * @param fundId Fund ID from FundContract
     * @param recipient Address to receive tokens
     * @param amount Amount of tokens to claim
     */
    function claimTokens(uint256 fundId, address recipient, uint256 amount) 
        external 
        onlyOwnerOrApprover 
        nonReentrant 
    {
        require(!isClaimPaused[fundId], "Claim is paused");
        (, , , , , bool isFundPaused, uint256 depositedAmount, uint256 withdrawAmount) = 
            IFundContract(fundContractAddress).funds(fundId);
        require(!isFundPaused, "Fund is paused in FundContract");
        require(depositedAmount >= withdrawAmount + amount, "Insufficient fund balance");
        require(recipient != address(0), "Invalid recipient address");
        require(amount > 0, "Amount must be greater than 0");

        // Call claim function from FundContract
        IFundContract(fundContractAddress).claim(fundId, recipient, amount);
        emit TokensClaimed(fundId, recipient, amount);
    }

    /**
     * @dev Checks if claiming is paused for a fund
     * @param fundId Fund ID
     * @return bool Whether claiming is paused
     */
    function isClaimingPaused(uint256 fundId) 
        external 
        view 
        returns (bool) 
    {
        return isClaimPaused[fundId];
    }
}