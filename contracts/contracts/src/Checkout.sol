// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract Checkout is ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 public constant BPS_DENOMINATOR = 10_000;
    uint16 public constant MAX_FEE_BPS = 1_000; // 10% cap

    struct Intent {
        address merchant;
        uint256 amount;
        uint64 expiry;
        bytes32 referenceId;
        bool paid;
        bool cancelled;
    }

    IERC20 public immutable usdc;
    uint16 public immutable feeBps;
    uint256 public nextIntentId = 1;
    uint256 public accruedFees;

    mapping(uint256 => Intent) public intents;
    mapping(address => uint256) public merchantBalances;

    event IntentCreated(uint256 indexed intentId, address indexed merchant, uint256 amount, uint64 expiry, bytes32 referenceId);
    event IntentPaid(uint256 indexed intentId, address indexed payer, uint256 amount, uint256 fee);
    event IntentCancelled(uint256 indexed intentId, address indexed merchant);
    event MerchantWithdrawn(address indexed merchant, uint256 amount);

    constructor(address _usdc, uint16 _feeBps) {
        require(_usdc != address(0), "zero usdc");
        require(_feeBps <= MAX_FEE_BPS, "fee too high");
        usdc = IERC20(_usdc);
        feeBps = _feeBps;
    }

    function createIntent(uint256 amount, uint64 expiry, bytes32 referenceId) external returns (uint256 id) {
        require(amount > 0, "zero amount");
        require(expiry > block.timestamp, "bad expiry");
        id = nextIntentId++;
        intents[id] = Intent(msg.sender, amount, expiry, referenceId, false, false);
        emit IntentCreated(id, msg.sender, amount, expiry, referenceId);
    }

    function pay(uint256 intentId) external nonReentrant {
        Intent storage it = intents[intentId];
        require(it.merchant != address(0), "unknown intent");
        require(!it.cancelled, "cancelled");
        require(!it.paid, "already paid");
        require(block.timestamp < it.expiry, "expired");

        uint256 fee = (it.amount * feeBps) / BPS_DENOMINATOR;
        uint256 net = it.amount - fee;

        it.paid = true;
        accruedFees += fee;
        merchantBalances[it.merchant] += net;

        usdc.safeTransferFrom(msg.sender, address(this), it.amount);
        emit IntentPaid(intentId, msg.sender, it.amount, fee);
    }

    function cancelIntent(uint256 intentId) external {
        Intent storage it = intents[intentId];
        require(it.merchant != address(0), "unknown intent");
        require(msg.sender == it.merchant, "not merchant");
        require(!it.paid && !it.cancelled, "finalized");
        it.cancelled = true;
        emit IntentCancelled(intentId, msg.sender);
    }

    function withdraw() external nonReentrant {
        uint256 bal = merchantBalances[msg.sender];
        require(bal > 0, "no balance");
        merchantBalances[msg.sender] = 0;
        usdc.safeTransfer(msg.sender, bal);
        emit MerchantWithdrawn(msg.sender, bal);
    }
}