// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract Checkout is ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 public constant MAX_FEE_BPS = 1_000; // 10%

    struct Intent {
        address merchant;
        address payer;
        uint256 amount;
        uint256 expiry;
        bytes32 referenceId;
        bool paid;
        bool cancelled;
        bool redeemed;
    }

    IERC20 public immutable usdc;
    uint256 public immutable feeBps;
    address public immutable feeOwner;
    uint256 public nextIntentId = 1;
    uint256 public accruedFees;

    mapping(uint256 => Intent) private intents;
    mapping(address => uint256) public merchantBalances;

    event IntentCreated(uint256 indexed id, address indexed merchant, uint256 amount, uint256 expiry, bytes32 referenceId);
    event IntentPaid(uint256 indexed id, address indexed payer, uint256 amount, uint256 fee);
    event IntentCancelled(uint256 indexed id);
    event IntentRedeemed(uint256 indexed id);
    event MerchantWithdrawn(address indexed merchant, uint256 amount);
    event FeesWithdrawn(uint256 amount);

    constructor(address _usdc, uint256 _feeBps) {
        require(_usdc != address(0), "zero usdc");
        require(_feeBps <= MAX_FEE_BPS, "fee too high");
        usdc = IERC20(_usdc);
        feeBps = _feeBps;
        feeOwner = msg.sender;
    }

    function getIntent(uint256 id) external view returns (Intent memory) {
        return intents[id];
    }

    function createIntent(uint256 amount, uint256 expiry, bytes32 referenceId) external returns (uint256 id) {
        require(amount > 0 && amount <= type(uint128).max, "bad amount");
        require(expiry > block.timestamp, "bad expiry");
        id = nextIntentId++;
        intents[id] = Intent(msg.sender, address(0), amount, expiry, referenceId, false, false, false);
        emit IntentCreated(id, msg.sender, amount, expiry, referenceId);
    }

    function pay(uint256 id) external nonReentrant {
        Intent storage it = intents[id];
        require(it.merchant != address(0), "unknown intent");
        require(!it.cancelled, "cancelled");
        require(!it.paid, "already paid");
        require(block.timestamp < it.expiry, "expired"); // the expiry second itself is too late

        uint256 fee = (it.amount * feeBps) / 10_000; // rounds down
        it.paid = true;
        it.payer = msg.sender;
        accruedFees += fee;
        merchantBalances[it.merchant] += it.amount - fee;

        usdc.safeTransferFrom(msg.sender, address(this), it.amount);
        emit IntentPaid(id, msg.sender, it.amount, fee);
    }

    function cancelIntent(uint256 id) external {
        Intent storage it = intents[id];
        require(msg.sender == it.merchant, "not merchant");
        require(!it.paid && !it.cancelled, "finalized");
        it.cancelled = true;
        emit IntentCancelled(id);
    }

    // Merchant marks a paid intent as used, so it can be served only once.
    function redeem(uint256 id) external {
        Intent storage it = intents[id];
        require(msg.sender == it.merchant, "not merchant");
        require(it.paid, "not paid");
        require(!it.redeemed, "already redeemed");
        require(block.timestamp < it.expiry, "expired");
        it.redeemed = true;
        emit IntentRedeemed(id);
    }

    function withdraw() external nonReentrant {
        uint256 bal = merchantBalances[msg.sender];
        require(bal > 0, "no balance");
        merchantBalances[msg.sender] = 0;
        usdc.safeTransfer(msg.sender, bal);
        emit MerchantWithdrawn(msg.sender, bal);
    }

    function withdrawFees() external nonReentrant {
        require(msg.sender == feeOwner, "not fee owner");
        uint256 amount = accruedFees;
        accruedFees = 0;
        usdc.safeTransfer(feeOwner, amount);
        emit FeesWithdrawn(amount);
    }
}
