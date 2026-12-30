// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

interface ICheckout {
    function usdc() external view returns (address);
    function pay(uint256 intentId) external;
}

contract SpendingAccount is ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 public constant DAY = 1 days;

    address public immutable owner;
    ICheckout public immutable checkout;
    IERC20 public immutable usdc;

    address public agent;
    bool public paused;

    uint256 public perTxLimit;
    uint256 public dailyLimit;
    uint256 public spentToday;
    uint64 public windowStart;

    mapping(address => bool) public allowedMerchants;

    event AgentUpdated(address indexed oldAgent, address indexed newAgent);
    event LimitsUpdated(uint256 perTxLimit, uint256 dailyLimit);
    event MerchantAllowed(address indexed merchant, bool allowed);
    event PausedSet(bool paused);
    event Deposited(address indexed from, uint256 amount);
    event Withdrawn(address indexed to, uint256 amount);
    event AgentPaidIntent(address indexed agent, address indexed merchant, uint256 intentId, uint256 amount);

    modifier onlyOwner() {
        require(msg.sender == owner, "not owner");
        _;
    }

    modifier onlyOwnerOrAgent() {
        require(msg.sender == owner || msg.sender == agent, "not authorized");
        _;
    }

    constructor(
        address _owner,
        address _agent,
        address _checkout,
        uint256 _perTxLimit,
        uint256 _dailyLimit
    ) {
        require(_owner != address(0) && _checkout != address(0), "zero address");
        require(_dailyLimit >= _perTxLimit, "daily < perTx");

        owner = _owner;
        agent = _agent;
        checkout = ICheckout(_checkout);
        usdc = IERC20(ICheckout(_checkout).usdc());
        perTxLimit = _perTxLimit;
        dailyLimit = _dailyLimit;
        windowStart = uint64(block.timestamp);
    }

    function deposit(uint256 amount) external {
        require(amount > 0, "zero amount");
        usdc.safeTransferFrom(msg.sender, address(this), amount);
        emit Deposited(msg.sender, amount);
    }

    function withdraw(uint256 amount, address to) external onlyOwner nonReentrant {
        require(to != address(0), "zero to");
        usdc.safeTransfer(to, amount);
        emit Withdrawn(to, amount);
    }

    function setAgent(address newAgent) external onlyOwner {
        emit AgentUpdated(agent, newAgent);
        agent = newAgent;
    }

    function revokeAgent() external onlyOwner {
        emit AgentUpdated(agent, address(0));
        agent = address(0);
    }

    function setPaused(bool _paused) external onlyOwner {
        paused = _paused;
        emit PausedSet(_paused);
    }

    function setLimits(uint256 _perTxLimit, uint256 _dailyLimit) external onlyOwner {
        require(_dailyLimit >= _perTxLimit, "daily < perTx");
        perTxLimit = _perTxLimit;
        dailyLimit = _dailyLimit;
        emit LimitsUpdated(_perTxLimit, _dailyLimit);
    }

    function setMerchantAllowed(address merchant, bool allowed) external onlyOwner {
        require(merchant != address(0), "zero merchant");
        allowedMerchants[merchant] = allowed;
        emit MerchantAllowed(merchant, allowed);
    }

    function payIntent(uint256 intentId, address merchant, uint256 amount) external onlyOwnerOrAgent nonReentrant {
        require(!paused, "paused");
        require(allowedMerchants[merchant], "merchant not allowed");
        require(amount > 0 && amount <= perTxLimit, "bad amount");

        if (block.timestamp >= uint256(windowStart) + DAY) {
            windowStart = uint64(block.timestamp);
            spentToday = 0;
        }

        uint256 nextSpent = spentToday + amount;
        require(nextSpent <= dailyLimit, "daily limit exceeded");
        spentToday = nextSpent;

        usdc.forceApprove(address(checkout), amount);
        checkout.pay(intentId);
        usdc.forceApprove(address(checkout), 0);

        emit AgentPaidIntent(msg.sender, merchant, intentId, amount);
    }
}