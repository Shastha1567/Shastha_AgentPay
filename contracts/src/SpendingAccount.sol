// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Checkout} from "./Checkout.sol";

contract SpendingAccount is ReentrancyGuard {
    using SafeERC20 for IERC20;

    address public immutable owner;
    Checkout public immutable checkout;
    IERC20 public immutable usdc;

    address public agent;
    bool public paused;
    uint256 public perTxCap;
    uint256 public dailyLimit;
    uint256 public windowStart;
    uint256 public spentInWindow;
    mapping(address => bool) public allowedMerchant;

    event PolicySet(uint256 perTxCap, uint256 dailyLimit);
    event MerchantSet(address indexed merchant, bool allowed);
    event AgentSet(address indexed agent);
    event PausedSet(bool paused);
    event Paid(uint256 indexed id, address indexed merchant, uint256 amount);
    event Withdrawn(uint256 amount);

    modifier onlyOwner() {
        require(msg.sender == owner, "not owner");
        _;
    }

    constructor(Checkout _checkout, address _agent, uint256 _cap, uint256 _daily) {
        owner = msg.sender;
        checkout = _checkout;
        usdc = _checkout.usdc();
        agent = _agent;
        perTxCap = _cap;
        dailyLimit = _daily;
        emit AgentSet(_agent);
        emit PolicySet(_cap, _daily);
    }

    function setPolicy(uint256 cap, uint256 daily) external onlyOwner {
        perTxCap = cap;
        dailyLimit = daily;
        emit PolicySet(cap, daily);
    }

    function setMerchant(address merchant, bool allowed) external onlyOwner {
        allowedMerchant[merchant] = allowed;
        emit MerchantSet(merchant, allowed);
    }

    function setPaused(bool value) external onlyOwner {
        paused = value;
        emit PausedSet(value);
    }

    // Pass address(0) to revoke the agent.
    function setAgent(address newAgent) external onlyOwner {
        agent = newAgent;
        emit AgentSet(newAgent);
    }

    function withdraw(uint256 amount) external onlyOwner {
        usdc.safeTransfer(owner, amount);
        emit Withdrawn(amount);
    }

    // The agent only picks an id. Merchant and amount come from Checkout.
    function pay(uint256 id) external nonReentrant {
        require(msg.sender == agent, "not agent");
        require(!paused, "paused");
        Checkout.Intent memory it = checkout.getIntent(id);
        require(allowedMerchant[it.merchant], "merchant not allowed");
        require(it.amount <= perTxCap, "over tx cap");

        if (block.timestamp >= windowStart + 1 days) {
            windowStart = block.timestamp;
            spentInWindow = 0;
        }
        require(spentInWindow + it.amount <= dailyLimit, "over daily limit");
        spentInWindow += it.amount;

        usdc.forceApprove(address(checkout), it.amount);
        checkout.pay(id);
        emit Paid(id, it.merchant, it.amount);
    }
}
